`timescale 1ns/1ps
`include "mq_defs.svh"

module tb_openloop_muqarnas_noc16 #(
    parameter integer SRC_Q_DEPTH = 64,
    parameter integer MAX_PID = 65535
);
    localparam integer N_PE = 16;
    localparam integer W = `MQ_W;

    reg clk;
    reg rst_n;
    reg [N_PE-1:0] tx_valid;
    reg [N_PE*W-1:0] tx_flit;
    wire [N_PE-1:0] tx_ready;
    wire [N_PE-1:0] rx_valid;
    wire [N_PE*W-1:0] rx_flit;
    reg [N_PE-1:0] rx_ready;
    reg [23:0] cfg_in;
    reg cfg_we;
    wire cfg_reject;
    wire cfg_pending;
    wire [23:0] cfg_active;
    wire [15:0] err_cnt;
    wire ovf_any;
    wire unf_any;
    wire [7:0] conflict_cycle;
    wire [15:0] occ_total;
    wire noc_empty;

    reg [W-1:0] q_flit [0:N_PE-1][0:SRC_Q_DEPTH-1];
    integer q_pid [0:N_PE-1][0:SRC_Q_DEPTH-1];
    integer q_head [0:N_PE-1];
    integer q_tail [0:N_PE-1];
    integer q_count [0:N_PE-1];
    reg [N_PE-1:0] accept_pending;

    reg [31:0] rng_arrival [0:N_PE-1];
    reg [31:0] rng_destination [0:N_PE-1];
    reg [31:0] rng_hotspot [0:N_PE-1];

    reg packet_seen [0:MAX_PID];
    reg packet_accepted [0:MAX_PID];
    reg packet_delivered [0:MAX_PID];
    reg packet_dropped [0:MAX_PID];
    integer packet_src [0:MAX_PID];
    integer packet_dst [0:MAX_PID];
    integer packet_payload [0:MAX_PID];
    integer packet_phase [0:MAX_PID];
    integer packet_offer_cycle [0:MAX_PID];
    integer packet_queued_cycle [0:MAX_PID];
    integer packet_accept_cycle [0:MAX_PID];
    integer packet_delivery_cycle [0:MAX_PID];

    integer offered_by_pe [0:N_PE-1];
    integer offered_window_by_pe [0:N_PE-1];
    integer queued_by_pe [0:N_PE-1];
    integer accepted_by_pe [0:N_PE-1];
    integer accepted_window_by_pe [0:N_PE-1];
    integer delivered_by_pe [0:N_PE-1];
    integer delivered_window_by_pe [0:N_PE-1];
    integer dropped_by_pe [0:N_PE-1];
    integer offered_total;
    integer queued_total;
    integer accepted_total;
    integer delivered_total;
    integer dropped_total;
    integer undelivered_total;
    integer offered_measurement;
    integer queued_measurement;
    integer accepted_measurement;
    integer delivered_measurement;
    integer dropped_measurement;
    integer undelivered_measurement;
    integer accepted_window;
    integer delivered_window;
    integer protocol_errors;
    integer policy_errors;
    integer rx_blocked_valid_cycles;

    longint source_latency_sum;
    longint network_latency_sum;
    longint end_to_end_latency_sum;
    integer latency_samples;

    integer cycle_count;
    integer run_base_cycle;
    integer run_cycle;
    integer run_active;
    integer next_pid;
    integer trace_cycle [0:MAX_PID-1];
    integer trace_src [0:MAX_PID-1];
    integer trace_pid [0:MAX_PID-1];
    integer trace_dst [0:MAX_PID-1];
    integer trace_payload [0:MAX_PID-1];
    integer trace_count;
    integer trace_cursor;

    string outdir;
    string trace_in;
    string trace_out;
    string mode_name;
    string pattern_name;
    string overflow_policy;
    integer pattern_code;
    integer seed;
    integer rate_per_1000;
    integer warmup_cycles;
    integer measurement_cycles;
    integer drain_limit_cycles;
    integer cfg_mode;
    integer rx_stall_cycles;
    integer fd_trace;
    integer fd_packets;
    integer fd_run;
    integer fd_pe;
    integer fd_in;
    integer rc;
    integer p;
    integer i;
    integer tick;
    integer drain_tick;
    integer total_traffic_cycles;
    integer drained;
    integer trace_last_cycle;
    integer trace_last_src;
    integer trace_row_cycle;
    integer trace_row_src;
    integer trace_row_pid;
    integer trace_row_dst;
    integer trace_row_payload;
    integer temp_pid;
    integer temp_src;
    integer temp_dst;
    integer temp_payload;
    integer temp_status;
    integer temp_source_wait;
    integer temp_network_latency;
    integer temp_end_to_end;
    integer run_status;
    integer qidx;
    integer draw;
    integer draw2;
    integer draw3;
    integer destination_rank;
    integer row;
    integer col;
    integer neighbor_count;
    integer neighbor_index;
    integer neighbor_list [0:3];
    integer chosen;
    integer source_wait;
    integer network_latency;
    integer end_to_end;
    integer all_sources_empty;
    integer vcd_unused;
    integer check_tx;
    integer check_rx;
    wire [31:0] tx_stability_violations;
    wire [31:0] rx_stability_violations;

    real accepted_rate_aggregate;
    real delivered_rate_aggregate;
    real accepted_rate_per_pe;
    real delivered_rate_per_pe;
    real source_latency_mean;
    real network_latency_mean;
    real end_to_end_latency_mean;
    string file_path;
    reg [8*512-1:0] trace_header;

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    muqarnas_noc16 #(.DEPTH(4)) dut (
        .clk(clk),
        .rst_n(rst_n),
        .tx_valid(tx_valid),
        .tx_flit(tx_flit),
        .tx_ready(tx_ready),
        .rx_valid(rx_valid),
        .rx_flit(rx_flit),
        .rx_ready(rx_ready),
        .cfg_in(cfg_in),
        .cfg_we(cfg_we),
        .cfg_reject(cfg_reject),
        .cfg_pending(cfg_pending),
        .cfg_active(cfg_active),
        .err_cnt(err_cnt),
        .ovf_any(ovf_any),
        .unf_any(unf_any),
        .conflict_cycle(conflict_cycle),
        .occ_total(occ_total),
        .noc_empty(noc_empty)
    );

    mq_hs_checker #(.N(N_PE), .W(W)) tx_checker (
        .clk(clk),
        .rst_n(rst_n),
        .valid(tx_valid),
        .flit(tx_flit),
        .ready(tx_ready),
        .violations(tx_stability_violations)
    );

    mq_hs_checker #(.N(N_PE), .W(W)) rx_checker (
        .clk(clk),
        .rst_n(rst_n),
        .valid(rx_valid),
        .flit(rx_flit),
        .ready(rx_ready),
        .violations(rx_stability_violations)
    );

    function automatic [31:0] xorshift32(input [31:0] value);
        reg [31:0] x;
        begin
            x = value;
            x = x ^ (x << 13);
            x = x ^ (x >> 17);
            x = x ^ (x << 5);
            xorshift32 = x;
        end
    endfunction

    function automatic [31:0] seed_mix(
        input integer master_seed,
        input integer pe,
        input integer stream_tag
    );
        reg [31:0] x;
        begin
            x = master_seed[31:0] ^
                (32'h9e3779b9 * (pe + 1)) ^
                (32'h85ebca6b * (stream_tag + 1));
            x = x ^ (x >> 16);
            x = x * 32'h7feb352d;
            x = x ^ (x >> 15);
            x = x * 32'h846ca68b;
            x = x ^ (x >> 16);
            if (x == 0) x = 32'h1;
            seed_mix = x;
        end
    endfunction

    task random_below(input integer pe, input integer bound, output integer result);
        reg [31:0] value;
        reg [63:0] limit;
        integer attempts;
        integer accepted;
        begin
            limit = (64'd4294967296 / bound) * bound;
            attempts = 0;
            accepted = 0;
            result = 0;
            while (!accepted && attempts < 1000) begin
                rng_destination[pe] = xorshift32(rng_destination[pe]);
                value = rng_destination[pe];
                attempts = attempts + 1;
                if ({32'd0, value} < limit) begin
                    result = value % bound;
                    accepted = 1;
                end
            end
            if (!accepted) begin
                protocol_errors = protocol_errors + 1;
                $display("OPENLOOP_ERROR: destination rejection limit exceeded for PE %0d", pe);
            end
        end
    endtask

    task choose_destination(input integer pe, output integer dst);
        integer rank;
        integer candidate;
        integer count;
        integer k;
        begin
            dst = -1;
            if (pattern_code == 0) begin
                random_below(pe, 15, rank);
                dst = rank;
                if (dst >= pe) dst = dst + 1;
            end else if (pattern_code == 1) begin
                row = pe / 4;
                col = pe % 4;
                dst = col * 4 + row;
                if (dst == pe) dst = 15 - pe;
            end else begin
                rng_hotspot[pe] = xorshift32(rng_hotspot[pe]);
                if ((pe != 5) && (rng_hotspot[pe] < 32'h80000000)) begin
                    dst = 5;
                end else if (pe == 5) begin
                    random_below(pe, 15, rank);
                    dst = rank;
                    if (dst >= pe) dst = dst + 1;
                end else begin
                    random_below(pe, 14, rank);
                    count = 0;
                    candidate = -1;
                    for (k = 0; k < N_PE; k = k + 1) begin
                        if ((k != pe) && (k != 5)) begin
                            if (count == rank) candidate = k;
                            count = count + 1;
                        end
                    end
                    dst = candidate;
                end
            end
            if ((dst < 0) || (dst >= N_PE) || (dst == pe)) begin
                protocol_errors = protocol_errors + 1;
                $display("OPENLOOP_ERROR: invalid destination %0d for PE %0d", dst, pe);
            end
        end
    endtask

    task offer_packet(
        input integer offer_cycle,
        input integer src,
        input integer requested_pid,
        input integer requested_dst,
        input integer requested_payload
    );
        integer pid;
        integer dst;
        integer payload;
        integer slot;
        integer phase;
        integer valid_offer;
        begin
            valid_offer = 1;
            pid = requested_pid;
            dst = requested_dst;
            payload = requested_payload;
            if (pid == 0) begin
                if (next_pid > MAX_PID) begin
                    protocol_errors = protocol_errors + 1;
                    $display("OPENLOOP_ERROR: 16-bit PID space exhausted");
                    valid_offer = 0;
                end else begin
                    pid = next_pid;
                    next_pid = next_pid + 1;
                    choose_destination(src, dst);
                    payload = ((pid * 16'h9e37) ^
                               ((src & 15) << 12) ^
                               ((dst & 15) << 8) ^
                               (pid & 255)) & 16'hffff;
                end
            end
            if (valid_offer &&
                ((pid < 1) || (pid > MAX_PID) || packet_seen[pid])) begin
                protocol_errors = protocol_errors + 1;
                $display("OPENLOOP_ERROR: invalid or reused PID %0d", pid);
                valid_offer = 0;
            end
            if (valid_offer &&
                ((dst < 0) || (dst >= N_PE) || (dst == src) ||
                 (payload < 0) || (payload > 65535))) begin
                protocol_errors = protocol_errors + 1;
                $display("OPENLOOP_ERROR: malformed offer PID %0d", pid);
                valid_offer = 0;
            end

            if (valid_offer) begin
                phase = (offer_cycle > warmup_cycles) ? 1 : 0;
                packet_seen[pid] = 1'b1;
                packet_src[pid] = src;
                packet_dst[pid] = dst;
                packet_payload[pid] = payload;
                packet_phase[pid] = phase;
                packet_offer_cycle[pid] = offer_cycle;
                packet_queued_cycle[pid] = -1;
                packet_accept_cycle[pid] = -1;
                packet_delivery_cycle[pid] = -1;
                offered_total = offered_total + 1;
                offered_by_pe[src] = offered_by_pe[src] + 1;
                if (phase) begin
                    offered_measurement = offered_measurement + 1;
                    offered_window_by_pe[src] = offered_window_by_pe[src] + 1;
                end
                $fdisplay(fd_trace, "%0d,%0d,%0d,%0d,%0d",
                          offer_cycle, src, pid, dst, payload);

                if (q_count[src] < SRC_Q_DEPTH) begin
                    slot = q_tail[src];
                    q_flit[src][slot] = {dst[3:0], src[3:0], pid[15:0], payload[15:0]};
                    q_pid[src][slot] = pid;
                    q_tail[src] = (q_tail[src] + 1) % SRC_Q_DEPTH;
                    q_count[src] = q_count[src] + 1;
                    packet_queued_cycle[pid] = offer_cycle;
                    queued_total = queued_total + 1;
                    queued_by_pe[src] = queued_by_pe[src] + 1;
                    if (phase) queued_measurement = queued_measurement + 1;
                end else begin
                    packet_dropped[pid] = 1'b1;
                    dropped_total = dropped_total + 1;
                    dropped_by_pe[src] = dropped_by_pe[src] + 1;
                    if (phase) dropped_measurement = dropped_measurement + 1;
                    if (overflow_policy == "fail") policy_errors = policy_errors + 1;
                end
            end
        end
    endtask

    task retire_accepted_heads;
        integer pe;
        begin
            for (pe = 0; pe < N_PE; pe = pe + 1) begin
                if (accept_pending[pe]) begin
                    if (q_count[pe] == 0) begin
                        protocol_errors = protocol_errors + 1;
                        $display("OPENLOOP_ERROR: accepted source queue is empty for PE %0d", pe);
                    end else begin
                        q_head[pe] = (q_head[pe] + 1) % SRC_Q_DEPTH;
                        q_count[pe] = q_count[pe] - 1;
                    end
                    accept_pending[pe] = 1'b0;
                end
            end
        end
    endtask

    task drive_source_heads;
        integer pe;
        begin
            for (pe = 0; pe < N_PE; pe = pe + 1) begin
                tx_valid[pe] = (q_count[pe] != 0);
                if (q_count[pe] != 0)
                    tx_flit[pe*W +: W] = q_flit[pe][q_head[pe]];
            end
        end
    endtask

    task process_trace_cycle(input integer current_tick);
        begin
            while ((trace_cursor < trace_count) &&
                   (trace_cycle[trace_cursor] == current_tick)) begin
                offer_packet(trace_cycle[trace_cursor],
                             trace_src[trace_cursor],
                             trace_pid[trace_cursor],
                             trace_dst[trace_cursor],
                             trace_payload[trace_cursor]);
                trace_cursor = trace_cursor + 1;
            end
            if ((trace_cursor < trace_count) &&
                (trace_cycle[trace_cursor] < current_tick)) begin
                protocol_errors = protocol_errors + 1;
                $display("OPENLOOP_ERROR: missed trace event at cycle %0d",
                         trace_cycle[trace_cursor]);
            end
        end
    endtask

    task process_stochastic_cycle(input integer current_tick);
        integer pe;
        reg [31:0] value;
        reg [63:0] threshold;
        begin
            threshold = (64'd4294967296 * rate_per_1000) / 1000;
            for (pe = 0; pe < N_PE; pe = pe + 1) begin
                rng_arrival[pe] = xorshift32(rng_arrival[pe]);
                value = rng_arrival[pe];
                if ({32'd0, value} < threshold) begin
                    offer_packet(current_tick, pe, 0, -1, 0);
                end
            end
        end
    endtask

    task source_tick(input integer current_tick, input integer generate_offers);
        integer pe;
        begin
            retire_accepted_heads();
            if (generate_offers) begin
                if (mode_name == "stochastic")
                    process_stochastic_cycle(current_tick);
                else
                    process_trace_cycle(current_tick);
            end
            if ((generate_offers != 0) &&
                (current_tick <= rx_stall_cycles))
                rx_ready = {N_PE{1'b0}};
            else
                rx_ready = {N_PE{1'b1}};
            drive_source_heads();
        end
    endtask

    function integer sources_empty;
        integer pe;
        begin
            sources_empty = 1;
            for (pe = 0; pe < N_PE; pe = pe + 1)
                if (q_count[pe] != 0) sources_empty = 0;
        end
    endfunction

    task load_trace;
        begin
            fd_in = $fopen(trace_in, "r");
            if (fd_in == 0) $fatal(1, "Cannot open trace input: %s", trace_in);
            rc = $fgets(trace_header, fd_in);
            if (rc == 0) $fatal(1, "Trace input is empty: %s", trace_in);
            trace_count = 0;
            trace_last_cycle = -1;
            trace_last_src = -1;
            rc = $fscanf(fd_in, "%d,%d,%d,%d,%d\n",
                         trace_row_cycle, trace_row_src, trace_row_pid,
                         trace_row_dst, trace_row_payload);
            while (rc == 5) begin
                if (trace_count >= MAX_PID)
                    $fatal(1, "Trace exceeds the 16-bit PID limit");
                if ((trace_row_cycle < 1) ||
                    (trace_row_cycle > (warmup_cycles + measurement_cycles)) ||
                    (trace_row_src < 0) || (trace_row_src >= N_PE) ||
                    (trace_row_pid < 1) || (trace_row_pid > MAX_PID) ||
                    (trace_row_dst < 0) || (trace_row_dst >= N_PE) ||
                    (trace_row_dst == trace_row_src) ||
                    (trace_row_payload < 0) || (trace_row_payload > 65535))
                    $fatal(1, "Invalid trace record at row %0d", trace_count + 2);
                if ((trace_row_cycle < trace_last_cycle) ||
                    ((trace_row_cycle == trace_last_cycle) &&
                     (trace_row_src <= trace_last_src)))
                    $fatal(1, "Trace records must sort by cycle, then unique source");
                trace_cycle[trace_count] = trace_row_cycle;
                trace_src[trace_count] = trace_row_src;
                trace_pid[trace_count] = trace_row_pid;
                trace_dst[trace_count] = trace_row_dst;
                trace_payload[trace_count] = trace_row_payload;
                trace_last_cycle = trace_row_cycle;
                trace_last_src = trace_row_src;
                trace_count = trace_count + 1;
                rc = $fscanf(fd_in, "%d,%d,%d,%d,%d\n",
                             trace_row_cycle, trace_row_src, trace_row_pid,
                             trace_row_dst, trace_row_payload);
            end
            if (!$feof(fd_in))
                $fatal(1, "Malformed trace record in %s", trace_in);
            $fclose(fd_in);
        end
    endtask

    task write_results;
        integer pid;
        integer pe;
        integer status_code;
        begin
            source_latency_mean = (latency_samples > 0) ?
                (source_latency_sum * 1.0 / latency_samples) : 0.0;
            network_latency_mean = (latency_samples > 0) ?
                (network_latency_sum * 1.0 / latency_samples) : 0.0;
            end_to_end_latency_mean = (latency_samples > 0) ?
                (end_to_end_latency_sum * 1.0 / latency_samples) : 0.0;
            accepted_rate_aggregate = (measurement_cycles > 0) ?
                (accepted_window * 1.0 / measurement_cycles) : 0.0;
            delivered_rate_aggregate = (measurement_cycles > 0) ?
                (delivered_window * 1.0 / measurement_cycles) : 0.0;
            accepted_rate_per_pe = (measurement_cycles > 0) ?
                (accepted_window * 1.0 / (measurement_cycles * N_PE)) : 0.0;
            delivered_rate_per_pe = (measurement_cycles > 0) ?
                (delivered_window * 1.0 / (measurement_cycles * N_PE)) : 0.0;

            $fdisplay(fd_run,
                "mode,pattern,seed,cfg_mode,src_queue_depth,overflow_policy,warmup_cycles,measurement_cycles,offered_total,queued_total,accepted_total,delivered_total,dropped_total,undelivered_total,offered_measurement,queued_measurement,accepted_measurement,delivered_measurement,dropped_measurement,undelivered_measurement,offered_event_window_packets_per_cycle,accepted_event_window_packets_per_cycle,delivered_event_window_packets_per_cycle,offered_event_window_packets_per_cycle_per_pe,accepted_event_window_packets_per_cycle_per_pe,delivered_event_window_packets_per_cycle_per_pe,source_wait_mean_cycles,network_latency_mean_cycles,end_to_end_mean_cycles,latency_samples,protocol_errors,policy_errors,drain_complete");
            $fdisplay(fd_run,
                "%s,%s,%0d,%0d,%0d,%s,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%f,%f,%f,%f,%f,%f,%f,%f,%f,%0d,%0d,%0d,%0d",
                mode_name, pattern_name, seed, cfg_mode, SRC_Q_DEPTH,
                overflow_policy, warmup_cycles, measurement_cycles,
                offered_total, queued_total, accepted_total, delivered_total,
                dropped_total, undelivered_total, offered_measurement,
                queued_measurement, accepted_measurement, delivered_measurement,
                dropped_measurement, undelivered_measurement,
                offered_measurement * 1.0 / measurement_cycles,
                accepted_rate_aggregate, delivered_rate_aggregate,
                offered_measurement * 1.0 / (measurement_cycles * N_PE),
                accepted_rate_per_pe, delivered_rate_per_pe,
                source_latency_mean, network_latency_mean,
                end_to_end_latency_mean, latency_samples, protocol_errors,
                policy_errors, drained);

            $fdisplay(fd_pe,
                "pe,offered_packets,queued_packets,accepted_packets,delivered_packets,dropped_packets,offered_packets_per_cycle,accepted_packets_per_cycle,delivered_packets_per_cycle");
            for (pe = 0; pe < N_PE; pe = pe + 1) begin
                $fdisplay(fd_pe, "%0d,%0d,%0d,%0d,%0d,%0d,%f,%f,%f",
                    pe, offered_by_pe[pe], queued_by_pe[pe],
                    accepted_by_pe[pe], delivered_by_pe[pe],
                    dropped_by_pe[pe],
                    offered_window_by_pe[pe] * 1.0 / measurement_cycles,
                    accepted_window_by_pe[pe] * 1.0 / measurement_cycles,
                    delivered_window_by_pe[pe] * 1.0 / measurement_cycles);
            end

            $fdisplay(fd_packets,
                "pid,src,dst,payload,phase,offer_cycle,queued_cycle,accept_cycle,delivery_cycle,status,drop_reason");
            for (pid = 1; pid <= MAX_PID; pid = pid + 1) begin
                if (packet_seen[pid]) begin
                    status_code = packet_delivered[pid] ? 3 :
                                  packet_dropped[pid] ? 4 :
                                  packet_accepted[pid] ? 2 : 5;
                    $fdisplay(fd_packets, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%s",
                        pid, packet_src[pid], packet_dst[pid],
                        packet_payload[pid], packet_phase[pid],
                        packet_offer_cycle[pid], packet_queued_cycle[pid],
                        packet_accept_cycle[pid], packet_delivery_cycle[pid],
                        status_code,
                        packet_dropped[pid] ? "SOURCE_QUEUE_FULL" : "");
                end
            end
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count = 0;
            accept_pending = {N_PE{1'b0}};
            rx_blocked_valid_cycles = 0;
        end else begin
            cycle_count = cycle_count + 1;
            run_cycle = cycle_count - run_base_cycle;
            if (run_active && (|(rx_valid & ~rx_ready)))
                rx_blocked_valid_cycles = rx_blocked_valid_cycles + 1;
            for (p = 0; p < N_PE; p = p + 1) begin
                accept_pending[p] = 1'b0;
                if (run_active && tx_valid[p] && tx_ready[p]) begin
                    temp_pid = tx_flit[p*W + 16 +: 16];
                    if ((temp_pid < 1) || (temp_pid > MAX_PID) ||
                        !packet_seen[temp_pid] ||
                        packet_accepted[temp_pid] ||
                        packet_dropped[temp_pid]) begin
                        protocol_errors = protocol_errors + 1;
                        $display("OPENLOOP_ERROR: invalid TX handshake PID %0d", temp_pid);
                    end else begin
                        packet_accepted[temp_pid] = 1'b1;
                        packet_accept_cycle[temp_pid] = run_cycle;
                        accepted_total = accepted_total + 1;
                        accepted_by_pe[p] = accepted_by_pe[p] + 1;
                        if (packet_phase[temp_pid])
                            accepted_measurement = accepted_measurement + 1;
                        if ((run_cycle > warmup_cycles) &&
                            (run_cycle <= warmup_cycles + measurement_cycles)) begin
                            accepted_window = accepted_window + 1;
                            accepted_window_by_pe[p] = accepted_window_by_pe[p] + 1;
                        end
                        accept_pending[p] = 1'b1;
                    end
                end
                if (run_active && rx_valid[p] && rx_ready[p]) begin
                    temp_pid = rx_flit[p*W + 16 +: 16];
                    temp_src = rx_flit[p*W + 32 +: 4];
                    temp_dst = rx_flit[p*W + 36 +: 4];
                    temp_payload = rx_flit[p*W +: 16];
                    if ((temp_pid < 1) || (temp_pid > MAX_PID) ||
                        !packet_seen[temp_pid] ||
                        !packet_accepted[temp_pid] ||
                        packet_delivered[temp_pid] ||
                        (temp_src != packet_src[temp_pid]) ||
                        (temp_dst != p) ||
                        (temp_dst != packet_dst[temp_pid]) ||
                        (temp_payload != packet_payload[temp_pid])) begin
                        protocol_errors = protocol_errors + 1;
                        $display("OPENLOOP_ERROR: invalid RX handshake at PE %0d, PID %0d",
                                 p, temp_pid);
                    end else begin
                        packet_delivered[temp_pid] = 1'b1;
                        packet_delivery_cycle[temp_pid] = run_cycle;
                        delivered_total = delivered_total + 1;
                        delivered_by_pe[p] = delivered_by_pe[p] + 1;
                        if (packet_phase[temp_pid])
                            delivered_measurement = delivered_measurement + 1;
                        if ((run_cycle > warmup_cycles) &&
                            (run_cycle <= warmup_cycles + measurement_cycles)) begin
                            delivered_window = delivered_window + 1;
                            delivered_window_by_pe[p] = delivered_window_by_pe[p] + 1;
                        end
                        if (packet_phase[temp_pid]) begin
                            temp_source_wait = packet_accept_cycle[temp_pid] -
                                               packet_offer_cycle[temp_pid];
                            temp_network_latency = run_cycle -
                                                   packet_accept_cycle[temp_pid];
                            temp_end_to_end = run_cycle -
                                              packet_offer_cycle[temp_pid];
                            source_latency_sum = source_latency_sum + temp_source_wait;
                            network_latency_sum = network_latency_sum + temp_network_latency;
                            end_to_end_latency_sum = end_to_end_latency_sum + temp_end_to_end;
                            latency_samples = latency_samples + 1;
                        end
                    end
                end
            end
            if (run_active && (ovf_any || unf_any))
                protocol_errors = protocol_errors + 1;
        end
    end

    initial begin
        rst_n = 1'b0;
        tx_valid = {N_PE{1'b0}};
        tx_flit = {(N_PE*W){1'b0}};
        rx_ready = {N_PE{1'b1}};
        cfg_in = 24'd0;
        cfg_we = 1'b0;
        accept_pending = {N_PE{1'b0}};
        cycle_count = 0;
        run_base_cycle = 0;
        run_cycle = 0;
        run_active = 0;
        next_pid = 1;
        trace_count = 0;
        trace_cursor = 0;
        offered_total = 0;
        queued_total = 0;
        accepted_total = 0;
        delivered_total = 0;
        dropped_total = 0;
        undelivered_total = 0;
        offered_measurement = 0;
        queued_measurement = 0;
        accepted_measurement = 0;
        delivered_measurement = 0;
        dropped_measurement = 0;
        undelivered_measurement = 0;
        accepted_window = 0;
        delivered_window = 0;
        protocol_errors = 0;
        policy_errors = 0;
        rx_blocked_valid_cycles = 0;
        source_latency_sum = 0;
        network_latency_sum = 0;
        end_to_end_latency_sum = 0;
        latency_samples = 0;
        drained = 0;
        pattern_code = 0;
        seed = 1;
        rate_per_1000 = 200;
        warmup_cycles = 100;
        measurement_cycles = 500;
        drain_limit_cycles = 5000;
        cfg_mode = 0;
        rx_stall_cycles = 0;
        mode_name = "stochastic";
        pattern_name = "uniform";
        overflow_policy = "fail";
        trace_in = "";
        outdir = "";

        if (!$value$plusargs("outdir=%s", outdir))
            $fatal(1, "Missing +outdir");
        if ($value$plusargs("mode=%s", mode_name)) begin end
        if ($value$plusargs("pattern=%s", pattern_name)) begin end
        if ($value$plusargs("seed=%d", seed)) begin end
        if ($value$plusargs("rate_per_1000=%d", rate_per_1000)) begin end
        if ($value$plusargs("warmup=%d", warmup_cycles)) begin end
        if ($value$plusargs("measurement=%d", measurement_cycles)) begin end
        if ($value$plusargs("drain_limit=%d", drain_limit_cycles)) begin end
        if ($value$plusargs("cfg=%d", cfg_mode)) begin end
        if ($value$plusargs("rx_stall_cycles=%d", rx_stall_cycles)) begin end
        if ($value$plusargs("overflow=%s", overflow_policy)) begin end
        if ($value$plusargs("trace_in=%s", trace_in)) begin end

        if (pattern_name == "uniform") pattern_code = 0;
        else if (pattern_name == "transpose") pattern_code = 1;
        else if (pattern_name == "hotspot") pattern_code = 2;
        else $fatal(1, "Unsupported pattern: %s", pattern_name);

        if ((mode_name != "stochastic") && (mode_name != "trace"))
            $fatal(1, "mode must be stochastic or trace");
        if ((mode_name == "trace") && (trace_in == ""))
            $fatal(1, "Trace mode requires +trace_in");
        if ((overflow_policy != "fail") && (overflow_policy != "drop_newest"))
            $fatal(1, "overflow must be fail or drop_newest");
        if ((SRC_Q_DEPTH < 1) || (SRC_Q_DEPTH > 4096))
            $fatal(1, "SRC_Q_DEPTH must be in [1,4096]");
        if ((rate_per_1000 < 0) || (rate_per_1000 > 1000) ||
            (warmup_cycles < 0) || (measurement_cycles < 1) ||
            (drain_limit_cycles < 1))
            $fatal(1, "Invalid traffic or phase parameters");
        if ((cfg_mode != 0) && (cfg_mode != 1))
            $fatal(1, "cfg must be 0 (tree-only) or 1 (express)");

        for (i = 0; i <= MAX_PID; i = i + 1) begin
            packet_seen[i] = 1'b0;
            packet_accepted[i] = 1'b0;
            packet_delivered[i] = 1'b0;
            packet_dropped[i] = 1'b0;
            packet_accept_cycle[i] = -1;
            packet_delivery_cycle[i] = -1;
        end
        for (p = 0; p < N_PE; p = p + 1) begin
            q_head[p] = 0;
            q_tail[p] = 0;
            q_count[p] = 0;
            offered_by_pe[p] = 0;
            offered_window_by_pe[p] = 0;
            queued_by_pe[p] = 0;
            accepted_by_pe[p] = 0;
            accepted_window_by_pe[p] = 0;
            delivered_by_pe[p] = 0;
            delivered_window_by_pe[p] = 0;
            dropped_by_pe[p] = 0;
            rng_arrival[p] = seed_mix(seed, p, 0);
            rng_destination[p] = seed_mix(seed, p, 1);
            rng_hotspot[p] = seed_mix(seed, p, 2);
        end

        if (mode_name == "trace") load_trace();

        file_path = $sformatf("%s/traffic_trace.csv", outdir);
        fd_trace = $fopen(file_path, "w");
        if (fd_trace == 0) $fatal(1, "Cannot open trace output: %s", file_path);
        $fdisplay(fd_trace, "cycle,src,pid,dst,payload");
        file_path = $sformatf("%s/packet_events.csv", outdir);
        fd_packets = $fopen(file_path, "w");
        if (fd_packets == 0) $fatal(1, "Cannot open packet output: %s", file_path);
        file_path = $sformatf("%s/run_metrics.csv", outdir);
        fd_run = $fopen(file_path, "w");
        if (fd_run == 0) $fatal(1, "Cannot open metrics output: %s", file_path);
        file_path = $sformatf("%s/pe_metrics.csv", outdir);
        fd_pe = $fopen(file_path, "w");
        if (fd_pe == 0) $fatal(1, "Cannot open PE metrics output: %s", file_path);

        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(negedge clk);
        cfg_in = (cfg_mode == 0) ? 24'd0 : 24'h7df7df;
        cfg_we = 1'b1;
        @(negedge clk);
        cfg_we = 1'b0;
        i = 0;
        while (cfg_pending && (i < 20)) begin
            @(negedge clk);
            i = i + 1;
        end
        if (cfg_pending || cfg_reject || (cfg_active != cfg_in))
            $fatal(1, "Configuration did not commit cleanly");

        run_base_cycle = cycle_count;
        run_active = 1;
        total_traffic_cycles = warmup_cycles + measurement_cycles;
        source_tick(1, 1);
        for (tick = 2; tick <= total_traffic_cycles; tick = tick + 1) begin
            @(negedge clk);
            source_tick(tick, 1);
        end
        if ((mode_name == "trace") && (trace_cursor != trace_count)) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: trace contains events outside the active schedule");
        end

        for (drain_tick = 0;
             (drain_tick < drain_limit_cycles) && !drained;
             drain_tick = drain_tick + 1) begin
            @(negedge clk);
            source_tick(total_traffic_cycles + drain_tick + 1, 0);
            if (sources_empty() && (tx_valid == 0) && noc_empty)
                drained = 1;
        end
        repeat (4) @(negedge clk);
        run_active = 0;

        for (i = 1; i <= MAX_PID; i = i + 1) begin
            if (packet_seen[i] &&
                !packet_delivered[i] &&
                !packet_dropped[i]) begin
                undelivered_total = undelivered_total + 1;
                if (packet_phase[i])
                    undelivered_measurement = undelivered_measurement + 1;
            end
        end
        if (!drained) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: drain limit reached");
        end
        if ((rx_stall_cycles > 0) && (rx_blocked_valid_cycles == 0)) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: RX backpressure was not observed");
            $display("OPENLOOP_RESULT: FAIL (RX backpressure was not observed)");
        end
        if (err_cnt != 0) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: DUT err_cnt=%0d", err_cnt);
        end
        if ((tx_stability_violations != 0) ||
            (rx_stability_violations != 0)) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: handshake stability violations TX=%0d RX=%0d",
                     tx_stability_violations, rx_stability_violations);
        end
        if (offered_total != (delivered_total + dropped_total + undelivered_total)) begin
            protocol_errors = protocol_errors + 1;
            $display("OPENLOOP_ERROR: packet conservation failed");
        end

        write_results();
        $fclose(fd_trace);
        $fclose(fd_packets);
        $fclose(fd_run);
        $fclose(fd_pe);
        $display("OPENLOOP_SUMMARY offered=%0d queued=%0d accepted=%0d delivered=%0d dropped=%0d undelivered=%0d rx_blocked_valid_cycles=%0d protocol_errors=%0d policy_errors=%0d",
                 offered_total, queued_total, accepted_total, delivered_total,
                 dropped_total, undelivered_total, rx_blocked_valid_cycles,
                 protocol_errors, policy_errors);
        if ((protocol_errors != 0) || (policy_errors != 0))
            $fatal(1, "Open-loop run failed validation");
        $display("OPENLOOP_RESULT: PASS");
        $finish;
    end

    initial begin
        #100000000;
        $display("OPENLOOP_RESULT: FAIL (watchdog)");
        $fatal(1, "Open-loop testbench watchdog expired");
    end
endmodule
