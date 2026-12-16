`include "mq_defs.svh"
// Self-checking testbench for muqarnas_noc16. Prints "TB_RESULT: PASS" only if every check passed;
// the Makefile/run script derives the exit code from the log (and from vvp's own exit status).
// Latency definition: cycles from the TX handshake (network accepts the flit) to the RX handshake at the
// destination PE port. Source-queueing delay is NOT included.
module tb_muqarnas_noc16;
    localparam integer W    = `MQ_W;
    localparam integer MAXP = 65536;
    localparam integer QD   = 512;

    // ------------------------------------------------------------ DUT + wiring
    reg clk;  initial clk = 1'b0;  always #5 clk = ~clk;
    reg rst_n;
    reg  [15:0]       tx_valid;
    reg  [16*W-1:0]   tx_flit_r;
    wire [15:0]       tx_ready;
    wire [15:0]       rx_valid;
    wire [16*W-1:0]   rx_flit;
    reg  [15:0]       rx_ready_r;
    reg  [23:0]       cfg_in;
    reg               cfg_we;
    wire              cfg_reject, cfg_pending;
    wire [23:0]       cfg_active;
    wire [15:0]       err_cnt;
    wire              ovf_any, unf_any, noc_empty;
    wire [7:0]        conflict_cycle;
    wire [15:0]       occ_total;

    muqarnas_noc16 #(.DEPTH(4)) dut (
        .clk(clk), .rst_n(rst_n),
        .tx_valid(tx_valid), .tx_flit(tx_flit_r), .tx_ready(tx_ready),
        .rx_valid(rx_valid), .rx_flit(rx_flit), .rx_ready(rx_ready_r),
        .cfg_in(cfg_in), .cfg_we(cfg_we), .cfg_reject(cfg_reject), .cfg_pending(cfg_pending),
        .cfg_active(cfg_active), .err_cnt(err_cnt), .ovf_any(ovf_any), .unf_any(unf_any),
        .conflict_cycle(conflict_cycle), .occ_total(occ_total), .noc_empty(noc_empty));

    wire [31:0] viol_up, viol_lat, viol_sw, viol_root, viol_rx;
    mq_hs_checker #(.N(16)) c_up   (.clk(clk), .rst_n(rst_n), .valid(dut.t_up_out_v),  .flit(dut.t_up_out_f),  .ready(dut.t_up_out_r),  .violations(viol_up));
    mq_hs_checker #(.N(48)) c_lat  (.clk(clk), .rst_n(rst_n), .valid(dut.t_lat_out_v), .flit(dut.t_lat_out_f), .ready(dut.t_lat_out_r), .violations(viol_lat));
    mq_hs_checker #(.N(20)) c_sw   (.clk(clk), .rst_n(rst_n), .valid(dut.sw_out_v),    .flit(dut.sw_out_f),    .ready(dut.sw_out_r),    .violations(viol_sw));
    mq_hs_checker #(.N(4))  c_root (.clk(clk), .rst_n(rst_n), .valid(dut.root_out_v),  .flit(dut.root_out_f),  .ready(dut.root_out_r),  .violations(viol_root));
    mq_hs_checker #(.N(16)) c_rx   (.clk(clk), .rst_n(rst_n), .valid(rx_valid),        .flit(rx_flit),         .ready(rx_ready_r),      .violations(viol_rx));
    wire [31:0] viol_total = viol_up + viol_lat + viol_sw + viol_root + viol_rx;

    // ------------------------------------------------------------ bookkeeping
    integer cyc;
    integer traffic_cycle;
    integer tb_errors, st_errs;
    reg     selftest_mode;
    integer test_id;
    reg [8*40-1:0] test_name;
    integer fd_sum, fd_pkt, fd_met;
    integer n_pass_tests, n_fail_tests;

    task tb_error(input [8*72-1:0] msg);
        begin
            if (selftest_mode) st_errs = st_errs + 1;
            else begin
                tb_errors = tb_errors + 1;
                $display("FAIL: test %0d (%0s): %0s @cyc %0d", test_id, test_name, msg, cyc);
            end
        end
    endtask

    // scoreboard
    reg [3:0]  sb_src [0:MAXP-1];
    reg [3:0]  sb_dst [0:MAXP-1];
    reg [15:0] sb_pay [0:MAXP-1];
    reg        sb_sent[0:MAXP-1];
    reg        sb_rcv [0:MAXP-1];
    reg        sb_meas[0:MAXP-1];
    integer    sb_off [0:MAXP-1];
    integer    sb_acc [0:MAXP-1];
    integer    sb_rcyc[0:MAXP-1];
    integer    hist   [0:4095];
    integer    flow_last [0:255];
    integer    pid_next;
    integer    n_created, n_sent, n_rcv, n_dup, n_corrupt, n_misdel, n_unknown, n_order, n_bad_sent, n_bad_created;
    integer    lat_sum, lat_cnt, lat_max, stall_cycles, occ_sum, occ_max, conf_sum, acc_win, del_win, cyc_win;
    reg        check_order, meas_on, pkt_log_on, gen_on;
    integer    first_pid_meas;

    // directed queues
    reg [3:0] dq_dst [0:16*QD-1];
    reg [3:0] dq_src [0:16*QD-1];
    integer   dq_head [0:15];
    integer   dq_tail [0:15];

    // generator state
    integer gen_pattern, gen_rate;
    reg [31:0] rng;
    task rnd(output [31:0] r);
        begin
            rng = rng ^ (rng << 13);
            rng = rng ^ (rng >> 17);
            rng = rng ^ (rng << 5);
            r = rng;
        end
    endtask

    integer viol_base;
    integer err_cnt_base_expect;

    task sb_clear;
        integer q;
        begin
            // Packet scoreboard entries are initialized individually before use.
            // Avoid clearing all MAXP entries on every traffic run.
            for (q = 0; q < 4096; q = q + 1) hist[q] = 0;
            for (q = 0; q < 256; q = q + 1) flow_last[q] = 0;
            for (q = 0; q < 16; q = q + 1) begin dq_head[q] = 0; dq_tail[q] = 0; end
            pid_next = 1; n_created = 0; n_sent = 0; n_rcv = 0; n_dup = 0; n_corrupt = 0; n_misdel = 0;
            n_unknown = 0; n_order = 0; n_bad_sent = 0; n_bad_created = 0;
            lat_sum = 0; lat_cnt = 0; lat_max = 0; stall_cycles = 0; occ_sum = 0; occ_max = 0; conf_sum = 0;
            acc_win = 0; del_win = 0; cyc_win = 0;
            viol_base = viol_total;
        end
    endtask

    // ------------------------------------------------------------ packet creation / checking
    reg [W-1:0] new_flit;
    task build_flit(input integer src, input integer dst, input integer sf);
        reg [31:0] t;
        reg [15:0] pay;
        reg [15:0] pid;
        begin
            if ((sf == src) && (dst != src)) begin
                pid = pid_next[15:0];
                t   = pid * 32'h9E37;
                pay = t[15:0] ^ {src[3:0], dst[3:0], pid[7:0]};
                if (pid_next >= MAXP - 1) tb_error("pid space exhausted");
                sb_src[pid_next] = src[3:0]; sb_dst[pid_next] = dst[3:0]; sb_pay[pid_next] = pay;
                sb_off[pid_next] = cyc; sb_sent[pid_next] = 1'b0; sb_rcv[pid_next] = 1'b0;
                pid_next = pid_next + 1; n_created = n_created + 1;
                new_flit = {dst[3:0], src[3:0], pid, pay};
            end else begin
                n_bad_created = n_bad_created + 1;
                new_flit = {dst[3:0], sf[3:0], 16'h0000, 16'hBAD0};
            end
        end
    endtask

    task on_tx_accept(input integer i);
        reg [15:0] pid;
        begin
            pid = tx_flit_r[i*W + 16 +: 16];
            if (pid == 16'd0) n_bad_sent = n_bad_sent + 1;
            else begin
                sb_sent[pid] = 1'b1; sb_acc[pid] = cyc; sb_meas[pid] = meas_on; n_sent = n_sent + 1;
                if (meas_on) acc_win = acc_win + 1;
            end
        end
    endtask

    task check_rx(input integer pe, input [W-1:0] f);
        reg [3:0] dstf, srcf; reg [15:0] pid, pay; integer lat, fi;
        begin
            dstf = f[39:36]; srcf = f[35:32]; pid = f[31:16]; pay = f[15:0];
            if (pid == 16'd0 || pid >= pid_next || !sb_sent[pid]) begin
                n_unknown = n_unknown + 1; tb_error("rx of unknown/unsent packet");
            end else if (sb_rcv[pid]) begin
                n_dup = n_dup + 1; tb_error("duplicate packet delivery");
            end else begin
                if (dstf != pe[3:0] || sb_dst[pid] != pe[3:0]) begin
                    n_misdel = n_misdel + 1; tb_error("packet delivered to wrong PE");
                end
                if (srcf != sb_src[pid] || dstf != sb_dst[pid] || pay != sb_pay[pid]) begin
                    n_corrupt = n_corrupt + 1; tb_error("corrupted header/payload");
                end
                sb_rcv[pid] = 1'b1; sb_rcyc[pid] = cyc; n_rcv = n_rcv + 1;
                lat = cyc - sb_acc[pid];
                if (sb_meas[pid]) begin
                    lat_sum = lat_sum + lat; lat_cnt = lat_cnt + 1;
                    if (lat > lat_max) lat_max = lat;
                    if (lat > 4095) hist[4095] = hist[4095] + 1; else hist[lat] = hist[lat] + 1;
                end
                if (meas_on) del_win = del_win + 1;
                fi = sb_src[pid] * 16 + sb_dst[pid];
                if (check_order && (flow_last[fi] > pid)) begin n_order = n_order + 1; tb_error("per-flow reordering"); end
                flow_last[fi] = pid;
                if (pkt_log_on)
                    $fdisplay(fd_pkt, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d", test_id, pid, sb_src[pid], sb_dst[pid],
                              sb_pay[pid], sb_off[pid], sb_acc[pid], cyc);
            end
        end
    endtask

    // ------------------------------------------------------------ traffic generator (pattern library)
    reg        g_want;
    integer    g_dst;
    task gen_try(input integer i);
        reg [31:0] r1, r2;
        integer d, rr, cc, nn, nb0, nb1, nb2, nb3;
        begin
            g_want = 1'b0; g_dst = 0;
            if (gen_pattern == 4) begin
                if (((traffic_cycle + i*4) % 64) < 16) g_want = 1'b1;
            end else begin
                rnd(r1);
                if ((r1 % 1000) < gen_rate) g_want = 1'b1;
            end
            if (g_want) begin
                rnd(r2);
                d = r2 % 15; if (d >= i) d = d + 1;                  // uniform over the other 15 PEs
                case (gen_pattern)
                    1: begin rnd(r1); if ((r1 % 100) < 50) d = 5; end // hotspot PE5, 50 %
                    2: begin rr = i / 4; cc = i % 4; d = cc*4 + rr; if (d == i) d = 15 - i; end // transpose
                    3: begin                                         // nearest neighbour (mesh adjacency)
                           rr = i / 4; cc = i % 4; nn = 0;
                           nb0 = -1; nb1 = -1; nb2 = -1; nb3 = -1;
                           if (rr > 0) begin nb0 = i - 4; nn = nn + 1; end
                           if (rr < 3) begin nb1 = i + 4; nn = nn + 1; end
                           if (cc > 0) begin nb2 = i - 1; nn = nn + 1; end
                           if (cc < 3) begin nb3 = i + 1; nn = nn + 1; end
                           rnd(r1); rr = r1 % nn;
                           d = -1;
                           if (nb0 >= 0) begin if (rr == 0) d = nb0; rr = rr - 1; end
                           if (nb1 >= 0) begin if (rr == 0) d = nb1; rr = rr - 1; end
                           if (nb2 >= 0) begin if (rr == 0) d = nb2; rr = rr - 1; end
                           if (nb3 >= 0) begin if (rr == 0) d = nb3; rr = rr - 1; end
                       end
                    default: ;
                endcase
                if (d == i || d < 0) d = (i + 1) % 16;
                g_dst = d;
            end
        end
    endtask

    // ------------------------------------------------------------ main clocked process: handshakes, monitor, generator
    integer i_pe;
    reg     pend_l;
    reg [W-1:0] rxf;
    integer qd_i, qs_i;
    initial begin cyc = 0; traffic_cycle = 0; rng = 32'h1234567; gen_on = 1'b0; meas_on = 1'b0; pkt_log_on = 1'b0; check_order = 1'b1; gen_pattern = 0; gen_rate = 0; end

    always @(posedge clk) begin
        cyc = cyc + 1;
        if (gen_on) traffic_cycle = traffic_cycle + 1;
        if (rst_n) begin
            for (i_pe = 0; i_pe < 16; i_pe = i_pe + 1) begin
                if (rx_valid[i_pe] && rx_ready_r[i_pe]) begin
                    rxf = rx_flit[i_pe*W +: W];
                    check_rx(i_pe, rxf);
                end
            end
            for (i_pe = 0; i_pe < 16; i_pe = i_pe + 1) begin
                pend_l = tx_valid[i_pe];
                if (pend_l && !tx_ready[i_pe]) begin if (meas_on) stall_cycles = stall_cycles + 1; end
                if (pend_l && tx_ready[i_pe]) begin on_tx_accept(i_pe); pend_l = 1'b0; end
                if (!pend_l) begin
                    if (dq_head[i_pe] != dq_tail[i_pe]) begin
                        qd_i = dq_dst[i_pe*QD + (dq_head[i_pe] % QD)];
                        qs_i = dq_src[i_pe*QD + (dq_head[i_pe] % QD)];
                        dq_head[i_pe] = dq_head[i_pe] + 1;
                        build_flit(i_pe, qd_i, qs_i);
                        tx_flit_r[i_pe*W +: W] <= new_flit;
                        pend_l = 1'b1;
                    end else if (gen_on) begin
                        gen_try(i_pe);
                        if (g_want) begin
                            build_flit(i_pe, g_dst, i_pe);
                            tx_flit_r[i_pe*W +: W] <= new_flit;
                            pend_l = 1'b1;
                        end
                    end
                end
                tx_valid[i_pe] <= pend_l;
            end
            if (meas_on) begin
                cyc_win = cyc_win + 1; occ_sum = occ_sum + occ_total; conf_sum = conf_sum + conflict_cycle;
            end
            if (occ_total > occ_max) occ_max = occ_total;
        end
    end

    // continuous protocol assertions (procedural equivalents)
    always @(posedge clk) if (rst_n) begin
        if (ovf_any) tb_error("FIFO overflow attempt (push while full)");
        if (unf_any) tb_error("FIFO underflow attempt (pop while empty)");
        if ((dut.t_lat_out_v & dut.t_lat_out_r & ~dut.t_link_en) != 48'd0) tb_error("transfer on a DISABLED lateral link");
    end

    // ------------------------------------------------------------ helper tasks
    task do_reset(input integer ncyc);
        begin
            @(negedge clk);
            gen_on = 1'b0; meas_on = 1'b0; tx_valid = 16'd0; cfg_we = 1'b0; cfg_in = 24'd0;
            rx_ready_r = {16{1'b1}};
            rst_n = 1'b0;
            repeat (ncyc) @(negedge clk);
            rst_n = 1'b1;
            repeat (2) @(negedge clk);
            sb_clear;
        end
    endtask

    task cfg_write(input [23:0] v);
        begin
            @(negedge clk); cfg_in = v; cfg_we = 1'b1;
            @(negedge clk); cfg_we = 1'b0;
        end
    endtask
    task cfg_wait;
        integer t;
        begin
            t = 0;
            while (cfg_pending && t < 5000) begin @(negedge clk); t = t + 1; end
            if (cfg_pending) tb_error("config commit timeout");
        end
    endtask

    task enqueue(input integer src, input integer dst, input integer sf);
        begin
            if ((dq_tail[src] - dq_head[src]) >= QD) tb_error("directed queue overflow (TB limit)");
            else begin
                dq_dst[src*QD + (dq_tail[src] % QD)] = dst[3:0];
                dq_src[src*QD + (dq_tail[src] % QD)] = sf[3:0];
                dq_tail[src] = dq_tail[src] + 1;
            end
        end
    endtask

    function all_queues_empty;
        input dummy;
        integer q;
        begin
            all_queues_empty = 1'b1;
            for (q = 0; q < 16; q = q + 1) if (dq_head[q] != dq_tail[q]) all_queues_empty = 1'b0;
        end
    endfunction

    task drain(input integer maxc);
        integer t;
        begin
            t = 0;
            while (t < maxc && !(all_queues_empty(1'b0) && (tx_valid == 16'd0) && (n_rcv == n_created) && noc_empty)) begin
                @(negedge clk); t = t + 1;
            end
            if (!(all_queues_empty(1'b0) && (tx_valid == 16'd0) && (n_rcv == n_created) && noc_empty))
                tb_error("drain timeout: packets stuck / lost (possible deadlock)");
            repeat (4) @(negedge clk);   // catch late duplicates
        end
    endtask

    integer te_start;
    task start_test(input integer id, input [8*40-1:0] nm);
        begin
            test_id = id; test_name = nm; te_start = tb_errors;
            $display("---- TEST %0d: %0s", id, nm);
        end
    endtask
    task final_checks(input integer expect_bad);
        integer q, lost;
        begin
            lost = 0;
            for (q = 1; q < pid_next; q = q + 1) if (sb_sent[q] && !sb_rcv[q]) lost = lost + 1;
            if (lost != 0) begin tb_errors = tb_errors + 1; $display("FAIL: test %0d: %0d packets LOST", test_id, lost); end
            if (n_sent != n_created) begin tb_errors = tb_errors + 1; $display("FAIL: test %0d: created %0d but only %0d accepted", test_id, n_created, n_sent); end
            if (n_rcv != n_created) begin tb_errors = tb_errors + 1; $display("FAIL: test %0d: created %0d delivered %0d", test_id, n_created, n_rcv); end
            if (err_cnt != expect_bad[15:0]) begin tb_errors = tb_errors + 1; $display("FAIL: test %0d: DUT err_cnt=%0d expected %0d", test_id, err_cnt, expect_bad); end
            if (viol_total != viol_base) begin tb_errors = tb_errors + 1; $display("FAIL: test %0d: %0d valid/ready stability violations", test_id, viol_total - viol_base); end
        end
    endtask
    task end_test;
        begin
            if (tb_errors == te_start) begin
                $display("TEST %0d %0s: PASS", test_id, test_name); n_pass_tests = n_pass_tests + 1;
                $fdisplay(fd_sum, "%0d,%0s,PASS,%0d,%0d,%0d,%0d,%0d,%0d", test_id, test_name, n_created, n_rcv, n_dup, n_corrupt, n_misdel, cyc);
            end else begin
                $display("TEST %0d %0s: FAIL", test_id, test_name); n_fail_tests = n_fail_tests + 1;
                $fdisplay(fd_sum, "%0d,%0s,FAIL,%0d,%0d,%0d,%0d,%0d,%0d", test_id, test_name, n_created, n_rcv, n_dup, n_corrupt, n_misdel, cyc);
            end
        end
    endtask

    function integer last_lat;     // latency of most recently created legal packet
        input dummy;
        begin last_lat = sb_rcyc[pid_next-1] - sb_acc[pid_next-1]; end
    endfunction

    function [23:0] rep6; input [5:0] v; begin rep6 = {v, v, v, v}; end endfunction

    task pctl(input integer num, input integer den, output integer val);
        integer need, cum, q;
        begin
            need = (lat_cnt * num + den - 1) / den; cum = 0; val = 0;
            for (q = 0; q < 4096; q = q + 1) begin
                cum = cum + hist[q];
                if (val == 0 && cum >= need && need > 0) val = q;
            end
        end
    endtask

    // ------------------------------------------------------------ traffic run (performance sweep)
    task run_traffic(input integer pat, input integer rate, input integer cfgmode, input integer seed,
                     input integer warm, input integer meas);
        real mean_lat, thr_a, thr_d, pdr, mean_occ;
        integer p50, p95, p99;
        reg [23:0] cv;
        begin
            $display("TRAFFIC_BEGIN pat=%0d rate=%0d cfg=%0d seed=%0d",
                     pat, rate, cfgmode, seed);
            do_reset(3);
            case (cfgmode) 0: cv = 24'd0; 1: cv = rep6(6'h1F); default: cv = rep6(6'h2F); endcase
            cfg_write(cv); cfg_wait;
            rng = (seed * 32'h9E3779B1) | 32'd1;
            gen_pattern = pat; gen_rate = rate; check_order = 1'b1;
            traffic_cycle = 0;
            gen_on = 1'b1;
            repeat (warm) @(negedge clk);
            meas_on = 1'b1;
            repeat (meas) @(negedge clk);
            meas_on = 1'b0; gen_on = 1'b0;
            drain(40000);
            $display("TRAFFIC_DRAINED pat=%0d cfg=%0d rate=%0d created=%0d sent=%0d received=%0d cyc=%0d",
                     pat, cfgmode, rate, n_created, n_sent, n_rcv, cyc);
            final_checks(0);
            mean_lat = (lat_cnt > 0) ? (lat_sum * 1.0) / lat_cnt : 0.0;
            thr_a    = (acc_win * 1.0) / (meas * 16.0);
            thr_d    = (del_win * 1.0) / (meas * 16.0);
            pdr      = (n_created > 0) ? (n_rcv * 1.0) / n_created : 1.0;
            mean_occ = (cyc_win > 0) ? (occ_sum * 1.0) / cyc_win : 0.0;
            pctl(50, 100, p50); pctl(95, 100, p95); pctl(99, 100, p99);
            $fdisplay(fd_met, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%f,%f,%0d,%0d,%0d,%0d,%f,%f,%0d,%f,%0d,%0d",
                pat, cfgmode, rate, seed, warm, meas, n_created, n_sent, n_rcv, n_dup, n_corrupt, n_misdel,
                pdr == 1.0 ? 0 : 1, pdr, mean_lat, p50, p95, p99, lat_max, thr_a, thr_d, stall_cycles, mean_occ, occ_max, conf_sum);
        end
    endtask

    // ------------------------------------------------------------ the test plan
    integer a, b, s, n, t, ok_i, seed_i, pat_i, rate_i, cm_i, lat_x, lat_t, lat_d, lat_dt, rep;
    reg [31:0] rr1;
    reg [5:0] vlist [0:6];
    reg [23:0] cfg_before;
    integer seeds_n, rates_n;
    integer sv_rcv, sv_dup, sv_cor, sv_mis, sv_unk, sv_dw, sv_lc, sv_ls, sv_lm;
    reg vcd_on;
    reg do_sweep, quick;
    integer rate_tab [0:2];

    initial begin
        tb_errors = 0; st_errs = 0; selftest_mode = 1'b0; n_pass_tests = 0; n_fail_tests = 0;
        rst_n = 1'b1; tx_valid = 16'd0; tx_flit_r = {(16*W){1'b0}}; rx_ready_r = {16{1'b1}}; cfg_in = 24'd0; cfg_we = 1'b0;
        test_id = 0; test_name = "init";
        quick = $test$plusargs("quick");
        vcd_on = $test$plusargs("vcd");
        if (vcd_on) begin $dumpfile("waveforms/noc16.vcd"); $dumpvars(0, dut); $dumpvars(1, tb_muqarnas_noc16.clk, tb_muqarnas_noc16.rst_n); end
        fd_sum = $fopen("results/raw/test_summary.csv", "w");
        fd_pkt = $fopen("results/raw/packets_directed.csv", "w");
        fd_met = $fopen("results/raw/metrics_sweep.csv", "w");
        $fdisplay(fd_sum, "test_id,name,status,created,delivered,dup,corrupt,misdelivered,end_cycle");
        $fdisplay(fd_pkt, "test_id,pid,src,dst,payload,offer_cycle,accept_cycle,rx_cycle");
        $fdisplay(fd_met, "pattern,cfg_mode,rate_per_1000,seed,warmup_cycles,measure_cycles,created,accepted,delivered,dup,corrupt,misdelivered,pdr_lt_1_flag,pdr,mean_latency_cycles,median_latency,p95_latency,p99_latency,max_latency,accepted_flits_per_cycle_per_pe_measurement_window,delivered_flits_per_cycle_per_pe_measurement_window,injection_stall_PE_cycles,mean_buffered_flits,max_buffered_flits_all_run,arb_conflicts");
        vlist[0] = 6'h00; vlist[1] = 6'h0F; vlist[2] = 6'h1F; vlist[3] = 6'h2F; vlist[4] = 6'h10; vlist[5] = 6'h20; vlist[6] = 6'h05;
        rate_tab[0] = 50; rate_tab[1] = 200; rate_tab[2] = 400;

        // ---- T01 reset / start-up
        start_test(1, "reset_and_startup");
        do_reset(4);
        if (!noc_empty) tb_error("NoC not empty after reset");
        if (rx_valid !== 16'd0) tb_error("rx_valid asserted after reset");
        if (tx_ready !== 16'hFFFF) tb_error("tx_ready not all 1 after reset");
        if (cfg_active !== 24'd0) tb_error("cfg not zero after reset");
        if (err_cnt !== 16'd0) tb_error("err_cnt not zero after reset");
        final_checks(0); end_test;

        // ---- T02 single packet, far destination (inter-domain: tile-switch-root-switch-tile)
        start_test(2, "single_packet_inter_domain");
        do_reset(3); pkt_log_on = 1'b1;
        enqueue(0, 15, 0); drain(200); final_checks(0);
        lat_d = last_lat(1'b0); $display("  inter-domain PE0->PE15 latency = %0d cycles (tree, 4 links)", lat_d);
        end_test;

        // ---- T03 adjacent PEs: tree-only vs express
        start_test(3, "adjacent_tree_vs_express");
        do_reset(3); enqueue(0, 1, 0); drain(200); lat_t = last_lat(1'b0);
        cfg_write(rep6(6'h0F)); cfg_wait; enqueue(0, 1, 0); drain(200); lat_x = last_lat(1'b0);
        $display("  PE0->PE1 latency: tree-only=%0d express=%0d", lat_t, lat_x);
        if (!(lat_x < lat_t)) tb_error("express latency not lower than tree latency");
        final_checks(0); end_test;

        // ---- T04 non-adjacent (diagonal) PEs inside a domain
        start_test(4, "diagonal_tree_vs_express");
        do_reset(3); enqueue(0, 5, 0); drain(200); lat_dt = last_lat(1'b0);
        cfg_write(rep6(6'h10)); cfg_wait; enqueue(0, 5, 0); drain(200); lat_x = last_lat(1'b0);
        cfg_write(rep6(6'h20)); cfg_wait; enqueue(0, 5, 0); drain(200); lat_d = last_lat(1'b0);   // anti-diagonal enabled: 0->5 is MAIN -> tree
        $display("  PE0->PE5 latency: tree=%0d main-diag=%0d anti-diag-cfg(tree path)=%0d", lat_dt, lat_x, lat_d);
        if (!(lat_x < lat_dt)) tb_error("diagonal express not faster");
        if (lat_d != lat_dt) tb_error("wrong-orientation diagonal must fall back to tree latency");
        final_checks(0); pkt_log_on = 1'b0; end_test;
        if (vcd_on) $dumpoff;   // waveform covers tests 1-4 only (keeps the file small)

        // ---- T05 all pairs, tree-only and fully configured
        for (cm_i = 0; cm_i < 2; cm_i = cm_i + 1) begin
            start_test(5 + cm_i, cm_i == 0 ? "all_pairs_tree_only" : "all_pairs_all_links");
            do_reset(3);
            if (cm_i == 1) begin cfg_write(rep6(6'h1F)); cfg_wait; end
            for (a = 0; a < 16; a = a + 1) for (b = 0; b < 16; b = b + 1) if (a != b) enqueue(a, b, a);
            drain(5000); final_checks(0); end_test;
        end

        // ---- T07 sequential stream with in-order check
        start_test(7, "stream_200_in_order");
        do_reset(3); check_order = 1'b1;
        for (n = 0; n < 200; n = n + 1) enqueue(3, 12, 3);
        drain(2000); final_checks(0); end_test;

        // ---- T08 simultaneous multi-source (transpose permutation, 50 pkts each)
        start_test(8, "simultaneous_transpose");
        do_reset(3);
        for (a = 0; a < 16; a = a + 1) begin
            b = (a % 4) * 4 + (a / 4); if (b == a) b = 15 - a;
            for (n = 0; n < 50; n = n + 1) enqueue(a, b, a);
        end
        drain(8000); final_checks(0); end_test;

        // ---- T09 contention: 15 sources -> PE5
        start_test(9, "hotspot_contention_15_to_1");
        do_reset(3); conf_sum = 0; meas_on = 1'b1;
        for (a = 0; a < 16; a = a + 1) if (a != 5) for (n = 0; n < 40; n = n + 1) enqueue(a, 5, a);
        drain(20000); meas_on = 1'b0; final_checks(0);
        if (conf_sum == 0) tb_error("no arbitration conflict observed under 15-to-1 contention");
        $display("  arbitration conflicts observed = %0d", conf_sum);
        end_test;

        // ---- T10 backpressure: destination PE9 stalls, FIFOs fill, then recovery
        start_test(10, "backpressure_fifo_full_recovery");
        do_reset(3); meas_on = 1'b0;
        rx_ready_r[9] = 1'b0;
        for (a = 0; a < 16; a = a + 1) if (a != 9 && a != 10) for (n = 0; n < 30; n = n + 1) enqueue(a, 9, a);
        repeat (400) @(negedge clk);
        if (n_rcv != 0) tb_error("packet delivered to a stalled PE");
        if (tx_valid == 16'd0) tb_error("no backpressure reached the sources while destination stalled");
        if (occ_max < 4) tb_error("buffers did not fill during stall");
        $display("  during stall: max buffered flits=%0d, pending sources mask=%h", occ_max, tx_valid);
        rx_ready_r[9] = 1'b1;
        drain(20000); final_checks(0); end_test;

        // ---- T11 intermittent stall at several PEs (stop/resume with random pattern)
        start_test(11, "random_rx_stall_resume");
        do_reset(3); rng = 32'hC0FFEE1; gen_pattern = 0; gen_rate = 200; check_order = 1'b1; gen_on = 1'b1;
        for (n = 0; n < 1500; n = n + 1) begin
            @(negedge clk); rnd(rr1); rx_ready_r = rr1[15:0] | rr1[31:16];
        end
        gen_on = 1'b0; rx_ready_r = {16{1'b1}}; drain(40000); final_checks(0); end_test;

        // ---- T12 invalid / illegal configuration
        start_test(12, "invalid_config_rejected");
        do_reset(3);
        cfg_write(rep6(6'h0F)); cfg_wait; cfg_before = cfg_active;
        @(negedge clk); cfg_in = {6'h00, 6'h30, 6'h00, 6'h00}; cfg_we = 1'b1; #1;
        if (cfg_reject !== 1'b1) tb_error("config with both diagonals of a domain was NOT rejected");
        @(negedge clk); cfg_we = 1'b0; repeat (5) @(negedge clk);
        if (cfg_active !== cfg_before) tb_error("rejected config altered the active configuration");
        if (cfg_pending) tb_error("rejected config left pending");
        @(negedge clk); cfg_in = rep6(6'h1F); cfg_we = 1'b1; #1;
        if (cfg_reject !== 1'b0) tb_error("legal config rejected");
        @(negedge clk); cfg_we = 1'b0; cfg_wait;
        if (cfg_active !== rep6(6'h1F)) tb_error("legal config not applied");
        final_checks(0); end_test;

        // ---- T13 reconfiguration under live traffic (single-hop rule => no loss expected)
        start_test(13, "reconfig_under_traffic");
        do_reset(3); rng = 32'hBEEF123; gen_pattern = 0; gen_rate = 200; check_order = 1'b0; gen_on = 1'b1;
        for (n = 0; n < 40; n = n + 1) begin
            repeat (40) @(negedge clk);
            rnd(rr1); s = rr1 % 7; cfg_write(rep6(vlist[s]));
        end
        gen_on = 1'b0; drain(40000); final_checks(0); check_order = 1'b1; end_test;

        // ---- T14 illegal injected packets: self-send and wrong source field are dropped + counted
        start_test(14, "illegal_packets_dropped_and_counted");
        do_reset(3);
        enqueue(4, 4, 4);      // self-send
        enqueue(3, 8, 7);      // wrong src field
        enqueue(2, 11, 2);     // one legal packet in between
        drain(500); final_checks(2);
        if (n_bad_sent != 2) tb_error("expected exactly 2 illegal packets consumed");
        end_test;

        // ---- T15 reset in the middle of traffic
        start_test(15, "reset_during_traffic");
        do_reset(3); rng = 32'hABCDE01; gen_pattern = 0; gen_rate = 400; gen_on = 1'b1;
        repeat (200) @(negedge clk);
        do_reset(3);
        if (!noc_empty) tb_error("buffers not flushed by reset");
        if (err_cnt !== 16'd0) tb_error("err_cnt not cleared by reset");
        enqueue(6, 9, 6); drain(300); final_checks(0); end_test;

        // ---- T16 checker self-test (negative tests): the checkers MUST flag these
        start_test(16, "checker_self_test_negative");
        do_reset(3);
        enqueue(1, 14, 1); drain(300);                    // one legal delivered packet (pid 1)
        sv_rcv = n_rcv; sv_dup = n_dup; sv_cor = n_corrupt; sv_mis = n_misdel; sv_unk = n_unknown;
        sv_dw = del_win; sv_lc = lat_cnt; sv_ls = lat_sum; sv_lm = lat_max;
        selftest_mode = 1'b1; st_errs = 0;
        rxf = {4'd14, 4'd1, 16'd1, sb_pay[1]};  check_rx(14, rxf); if (st_errs != 1) begin selftest_mode = 1'b0; tb_error("checker missed DUPLICATE"); selftest_mode = 1'b1; end
        sb_rcv[1] = 1'b0; st_errs = 0;
        rxf = {4'd14, 4'd1, 16'd1, sb_pay[1] ^ 16'h0001}; check_rx(14, rxf); if (st_errs != 1) begin selftest_mode = 1'b0; tb_error("checker missed CORRUPT payload"); selftest_mode = 1'b1; end
        sb_rcv[1] = 1'b0; st_errs = 0;
        rxf = {4'd14, 4'd1, 16'd1, sb_pay[1]}; check_rx(3, rxf);     if (st_errs < 1) begin selftest_mode = 1'b0; tb_error("checker missed WRONG-DESTINATION"); selftest_mode = 1'b1; end
        sb_rcv[1] = 1'b0; st_errs = 0;
        rxf = {4'd14, 4'd1, 16'd999, 16'h1234}; check_rx(14, rxf);   if (st_errs != 1) begin selftest_mode = 1'b0; tb_error("checker missed UNKNOWN packet"); selftest_mode = 1'b1; end
        selftest_mode = 1'b0;
        n_rcv = sv_rcv; n_dup = sv_dup; n_corrupt = sv_cor; n_misdel = sv_mis; n_unknown = sv_unk;
        del_win = sv_dw; lat_cnt = sv_lc; lat_sum = sv_ls; lat_max = sv_lm;
        // lost-packet detector: pretend a sent packet never arrived
        sb_sent[pid_next] = 1'b1; sb_rcv[pid_next] = 1'b0; pid_next = pid_next + 1;
        n = tb_errors; selftest_mode = 1'b1; st_errs = 0;
        lat_x = 0; for (a = 1; a < pid_next; a = a + 1) if (sb_sent[a] && !sb_rcv[a]) lat_x = lat_x + 1;
        selftest_mode = 1'b0;
        // restore state so that this test's own final checks do not trip on the synthetic entries
        sb_sent[pid_next-1] = 1'b0; pid_next = pid_next - 1; sb_rcv[1] = 1'b1;
        if (lat_x < 1) tb_error("lost-packet scan failed to detect missing packet");
        final_checks(0); end_test;

        // ---- T17 performance / traffic-pattern sweep (RTL cycles, raw CSV)
        seeds_n = quick ? 1 : 2; rates_n = quick ? 1 : 3;
        start_test(17, "pattern_sweep");
        for (pat_i = 0; pat_i < 5; pat_i = pat_i + 1)
            for (rate_i = 0; rate_i < ((pat_i == 4) ? 1 : rates_n); rate_i = rate_i + 1)
                for (cm_i = 0; cm_i < 2; cm_i = cm_i + 1)
                    for (seed_i = 1; seed_i <= seeds_n; seed_i = seed_i + 1)
                        run_traffic(pat_i, (pat_i == 4) ? 0 : rate_tab[rate_i], cm_i, seed_i, 200, quick ? 500 : 1000);
        end_test;

        // ---- summary
        $display("=====================================================");
        $display("TB_SUMMARY tests_passed=%0d tests_failed=%0d total_errors=%0d cycles=%0d", n_pass_tests, n_fail_tests, tb_errors, cyc);
        if (tb_errors == 0 && n_fail_tests == 0) $display("TB_RESULT: PASS");
        else                                     $display("TB_RESULT: FAIL");
        $fclose(fd_sum); $fclose(fd_pkt); $fclose(fd_met);
        $finish;
    end

    // global watchdog (prevents an infinite hang of the testbench)
    initial begin
        #200_000_000;
        $display("FAIL: global watchdog expired");
        $display("TB_RESULT: FAIL");
        $finish;
    end
endmodule
