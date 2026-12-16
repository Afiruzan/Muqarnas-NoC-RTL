`include "mq_defs.svh"
// Muqarnas-NoC, 16 PEs: 16 PE/router tiles, 4 domain switches (regional level), 1 root switch.
// Tree backbone is always connected. Per domain 6 configurable single-hop links:
//   cfg bit order per domain d (cfg[d*6 +: 6]): 0=H(loc0-1) 1=H(loc2-3) 2=V(loc0-2) 3=V(loc1-3) 4=D main(loc0-3) 5=D anti(loc1-2)
// Illegal configuration (both diagonals of a domain, crossing links) is REJECTED and never applied.
// A legal request is committed only when no tile holds a stalled (valid && !ready) packet, so that a
// presented packet never changes output channel while it is waiting.
module muqarnas_noc16 #(parameter integer DEPTH = 4) (
    input  wire                      clk,
    input  wire                      rst_n,
    input  wire [15:0]               tx_valid,
    input  wire [16*`MQ_W-1:0]       tx_flit,
    output wire [15:0]               tx_ready,
    output wire [15:0]               rx_valid,
    output wire [16*`MQ_W-1:0]       rx_flit,
    input  wire [15:0]               rx_ready,
    input  wire [23:0]               cfg_in,
    input  wire                      cfg_we,
    output wire                      cfg_reject,
    output wire                      cfg_pending,
    output wire [23:0]               cfg_active,
    output reg  [15:0]               err_cnt,
    output wire                      ovf_any,
    output wire                      unf_any,
    output wire [7:0]                conflict_cycle,
    output wire [15:0]               occ_total,
    output wire                      noc_empty
);
    `include "mq_funcs.svh"
    localparam integer W = `MQ_W;

    // ---------------- configuration ----------------
    reg [23:0] cfg_reg, cfg_next;
    reg        cfg_pend;
    reg        cfg_ok;
    integer    cd;
    always @* begin
        cfg_ok = 1'b1;
        for (cd = 0; cd < 4; cd = cd + 1)
            if (cfg_in[cd*6 + 4] && cfg_in[cd*6 + 5]) cfg_ok = 1'b0;   // crossing diagonals forbidden
    end
    assign cfg_reject  = cfg_we & ~cfg_ok;
    assign cfg_pending = cfg_pend;
    assign cfg_active  = cfg_reg;
    wire any_stalled = |(tx_valid & ~tx_ready);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_reg <= 24'd0; cfg_next <= 24'd0; cfg_pend <= 1'b0;
        end else begin
            if (cfg_we && cfg_ok) begin cfg_next <= cfg_in; cfg_pend <= 1'b1; end
            else if (cfg_pend && !any_stalled) begin cfg_reg <= cfg_next; cfg_pend <= 1'b0; end
        end
    end

    // ---------------- wiring buses ----------------
    wire [15:0]       t_up_out_v, t_up_out_r, t_up_in_v, t_up_in_r;
    wire [16*W-1:0]   t_up_out_f, t_up_in_f;
    wire [47:0]       t_lat_out_v, t_lat_out_r, t_lat_in_v, t_lat_in_r, t_link_en;
    wire [48*W-1:0]   t_lat_out_f, t_lat_in_f;
    wire [19:0]       sw_in_v, sw_in_r, sw_out_v, sw_out_r;
    wire [20*W-1:0]   sw_in_f, sw_out_f;
    wire [3:0]        root_in_v, root_in_r, root_out_v, root_out_r;
    wire [4*W-1:0]    root_in_f, root_out_f;
    wire [15:0]      t_err, t_ovf, t_unf, t_conf;
    wire [16*8-1:0]  t_occ;
    wire [3:0]       sw_ovf, sw_unf;
    wire [15:0]      sw_conf;
    wire [31:0]      sw_occ;
    wire             root_ovf, root_unf;
    wire [3:0]       root_conf;
    wire [7:0]       root_occ;

    genvar d, l, k;
    generate
        for (d = 0; d < 4; d = d + 1) begin : g_dom
            for (l = 0; l < 4; l = l + 1) begin : g_loc
                localparam integer PE = mq_pe(d, l);
                // link enables for this tile (see cfg bit order)
                assign t_link_en[PE*3 + 0] = cfg_reg[d*6 + (l >> 1)];
                assign t_link_en[PE*3 + 1] = cfg_reg[d*6 + 2 + (l & 1)];
                assign t_link_en[PE*3 + 2] = cfg_reg[d*6 + 4 + (((l == 1) || (l == 2)) ? 1 : 0)];
                mq_tile #(.PE(PE), .DEPTH(DEPTH)) u_tile (
                    .clk(clk), .rst_n(rst_n),
                    .tx_valid(tx_valid[PE]), .tx_flit(tx_flit[PE*W +: W]), .tx_ready(tx_ready[PE]),
                    .rx_valid(rx_valid[PE]), .rx_flit(rx_flit[PE*W +: W]), .rx_ready(rx_ready[PE]),
                    .up_out_valid(t_up_out_v[PE]), .up_out_flit(t_up_out_f[PE*W +: W]), .up_out_ready(t_up_out_r[PE]),
                    .up_in_valid(t_up_in_v[PE]),   .up_in_flit(t_up_in_f[PE*W +: W]),   .up_in_ready(t_up_in_r[PE]),
                    .lat_out_valid(t_lat_out_v[PE*3 +: 3]), .lat_out_flit(t_lat_out_f[PE*3*W +: 3*W]),
                    .lat_out_ready(t_lat_out_r[PE*3 +: 3]),
                    .lat_in_valid(t_lat_in_v[PE*3 +: 3]),   .lat_in_flit(t_lat_in_f[PE*3*W +: 3*W]),
                    .lat_in_ready(t_lat_in_r[PE*3 +: 3]),
                    .link_en(t_link_en[PE*3 +: 3]),
                    .err_pulse(t_err[PE]), .ovf_any(t_ovf[PE]), .unf_any(t_unf[PE]),
                    .eject_conflict(t_conf[PE]), .occ(t_occ[PE*8 +: 8]));
                // tile <-> domain switch (switch port l)
                assign sw_in_v[d*5 + l]               = t_up_out_v[PE];
                assign sw_in_f[(d*5 + l)*W +: W]      = t_up_out_f[PE*W +: W];
                assign t_up_out_r[PE]                 = sw_in_r[d*5 + l];
                assign t_up_in_v[PE]                  = sw_out_v[d*5 + l];
                assign t_up_in_f[PE*W +: W]           = sw_out_f[(d*5 + l)*W +: W];
                assign sw_out_r[d*5 + l]              = t_up_in_r[PE];
                // lateral links: out[k] of this tile feeds in[k] of partner (loc ^ (k+1))
                for (k = 0; k < 3; k = k + 1) begin : g_lat
                    localparam integer PP = mq_pe(d, l ^ (k + 1));
                    assign t_lat_in_v[PP*3 + k]              = t_lat_out_v[PE*3 + k];
                    assign t_lat_in_f[(PP*3 + k)*W +: W]     = t_lat_out_f[(PE*3 + k)*W +: W];
                    assign t_lat_out_r[PE*3 + k]             = t_lat_in_r[PP*3 + k];
                end
            end
            mq_switch #(.NP(5), .IS_ROOT(0), .DOM(d), .DEPTH(DEPTH)) u_sw (
                .clk(clk), .rst_n(rst_n),
                .in_valid(sw_in_v[d*5 +: 5]), .in_flit(sw_in_f[d*5*W +: 5*W]), .in_ready(sw_in_r[d*5 +: 5]),
                .out_valid(sw_out_v[d*5 +: 5]), .out_flit(sw_out_f[d*5*W +: 5*W]), .out_ready(sw_out_r[d*5 +: 5]),
                .ovf_any(sw_ovf[d]), .unf_any(sw_unf[d]), .conflict_cnt(sw_conf[d*4 +: 4]), .occ(sw_occ[d*8 +: 8]));
            // domain switch uplink port 4 <-> root port d
            assign root_in_v[d]                = sw_out_v[d*5 + 4];
            assign root_in_f[d*W +: W]         = sw_out_f[(d*5 + 4)*W +: W];
            assign sw_out_r[d*5 + 4]           = root_in_r[d];
            assign sw_in_v[d*5 + 4]            = root_out_v[d];
            assign sw_in_f[(d*5 + 4)*W +: W]   = root_out_f[d*W +: W];
            assign root_out_r[d]               = sw_in_r[d*5 + 4];
        end
    endgenerate

    mq_switch #(.NP(4), .IS_ROOT(1), .DOM(0), .DEPTH(DEPTH)) u_root (
        .clk(clk), .rst_n(rst_n),
        .in_valid(root_in_v), .in_flit(root_in_f), .in_ready(root_in_r),
        .out_valid(root_out_v), .out_flit(root_out_f), .out_ready(root_out_r),
        .ovf_any(root_ovf), .unf_any(root_unf), .conflict_cnt(root_conf), .occ(root_occ));

    // ---------------- status aggregation ----------------
    integer a;
    reg [7:0]  conf_s;
    reg [15:0] occ_s, err_n;
    always @* begin
        conf_s = {4'd0, root_conf};
        occ_s  = {8'd0, root_occ};
        err_n  = 16'd0;
        for (a = 0; a < 16; a = a + 1) begin
            conf_s = conf_s + (t_conf[a] ? 8'd1 : 8'd0);
            occ_s  = occ_s + {8'd0, t_occ[a*8 +: 8]};
            err_n  = err_n + (t_err[a] ? 16'd1 : 16'd0);
        end
        for (a = 0; a < 4; a = a + 1) begin
            conf_s = conf_s + {4'd0, sw_conf[a*4 +: 4]};
            occ_s  = occ_s + {8'd0, sw_occ[a*8 +: 8]};
        end
    end
    assign conflict_cycle = conf_s;
    assign occ_total      = occ_s;
    assign noc_empty      = (occ_s == 16'd0);
    assign ovf_any        = (|t_ovf) | (|sw_ovf) | root_ovf;
    assign unf_any        = (|t_unf) | (|sw_unf) | root_unf;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) err_cnt <= 16'd0;
        else        err_cnt <= err_cnt + err_n;
    end
endmodule
