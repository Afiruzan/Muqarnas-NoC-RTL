`include "mq_defs.svh"
// PE/router tile. TERMINAL-ONLY: it injects packets (from its PE) and ejects packets (to its PE); it never
// forwards transit traffic. A locally injected packet leaves on the tree uplink or, if the destination is in the
// same domain AND the corresponding configurable link is enabled, on ONE lateral link directly to the destination
// tile (single-hop express rule). Lateral index k: 0 = H (loc^1), 1 = V (loc^2), 2 = D (loc^3).
module mq_tile #(
    parameter integer PE    = 0,
    parameter integer DEPTH = 4
) (
    input  wire                  clk,
    input  wire                  rst_n,
    // PE side
    input  wire                  tx_valid,
    input  wire [`MQ_W-1:0]      tx_flit,
    output wire                  tx_ready,
    output wire                  rx_valid,
    output wire [`MQ_W-1:0]      rx_flit,
    input  wire                  rx_ready,
    // tree uplink / downlink
    output wire                  up_out_valid,
    output wire [`MQ_W-1:0]      up_out_flit,
    input  wire                  up_out_ready,
    input  wire                  up_in_valid,
    input  wire [`MQ_W-1:0]      up_in_flit,
    output wire                  up_in_ready,
    // lateral links
    output wire [2:0]            lat_out_valid,
    output wire [3*`MQ_W-1:0]    lat_out_flit,
    input  wire [2:0]            lat_out_ready,
    input  wire [2:0]            lat_in_valid,
    input  wire [3*`MQ_W-1:0]    lat_in_flit,
    output wire [2:0]            lat_in_ready,
    input  wire [2:0]            link_en,
    // status
    output wire                  err_pulse,       // illegal injected packet (self-send or wrong src) dropped
    output wire                  ovf_any,
    output wire                  unf_any,
    output wire                  eject_conflict,
    output wire [7:0]            occ
);
    `include "mq_funcs.svh"
    localparam integer W      = `MQ_W;
    localparam integer MY_DOM = mq_dom(PE);
    localparam integer MY_LOC = mq_loc(PE);
    localparam [3:0] PE_ID = 4'(PE);
    localparam integer CW     = $clog2(DEPTH) + 1;

    // ---------------- injection ----------------
    wire [3:0] t_dst = tx_flit[39:36];
    wire [3:0] t_src = tx_flit[35:32];
    wire [31:0] t_dom = mq_dom(int'(t_dst));
    wire [1:0] t_loc = 2'(mq_loc(int'(t_dst)));
    wire       bad = (t_dst == PE_ID) | (t_src != PE_ID);
    wire       same_dom = (t_dom == MY_DOM);
    wire [1:0] diff = t_loc[1:0] ^ MY_LOC[1:0];
    reg  [1:0] sel;      // 0 up, 1 H, 2 V, 3 D
    reg        rdy;
    always @* begin
        sel = 2'd0;
        if (same_dom) begin
            if      (diff == 2'd1 && link_en[0]) sel = 2'd1;
            else if (diff == 2'd2 && link_en[1]) sel = 2'd2;
            else if (diff == 2'd3 && link_en[2]) sel = 2'd3;
        end
        case (sel)
            2'd0:    rdy = up_out_ready;
            2'd1:    rdy = lat_out_ready[0];
            2'd2:    rdy = lat_out_ready[1];
            default: rdy = lat_out_ready[2];
        endcase
    end
    assign up_out_valid  = tx_valid & ~bad & (sel == 2'd0);
    assign up_out_flit   = tx_flit;
    assign lat_out_valid = {3{tx_valid & ~bad}} & {(sel == 2'd3), (sel == 2'd2), (sel == 2'd1)};
    assign lat_out_flit  = {tx_flit, tx_flit, tx_flit};
    assign tx_ready      = bad | rdy;
    assign err_pulse     = tx_valid & bad;

    // ---------------- ejection (4 inbound channels: 0 = tree, 1..3 = lateral) ----------------
    wire [3:0]     e_in_v = {lat_in_valid, up_in_valid};
    wire [4*W-1:0] e_in_f = {lat_in_flit, up_in_flit};
    wire [3:0]     e_full, e_empty, e_ovf, e_unf, e_pop, e_gnt, e_req;
    wire [4*W-1:0] e_head;
    wire [4*CW-1:0] e_cnt;
    genvar gi;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : g_e
            mq_fifo #(.W(W), .DEPTH(DEPTH)) u_fifo (
                .clk(clk), .rst_n(rst_n),
                .push(e_in_v[gi] & ~e_full[gi]), .din(e_in_f[gi*W +: W]), .full(e_full[gi]),
                .pop(e_pop[gi]), .dout(e_head[gi*W +: W]), .empty(e_empty[gi]),
                .count(e_cnt[gi*CW +: CW]), .ovf(e_ovf[gi]), .unf(e_unf[gi]));
            assign e_req[gi] = ~e_empty[gi];
            assign e_pop[gi] = e_gnt[gi] & rx_ready;
        end
    endgenerate
    assign up_in_ready  = ~e_full[0];
    assign lat_in_ready = ~e_full[3:1];

    mq_rr_arb #(.N(4)) u_arb (.clk(clk), .rst_n(rst_n), .req(e_req), .advance(rx_ready), .grant(e_gnt));
    assign rx_valid = |e_gnt;
    assign rx_flit  = (e_head[0*W +: W] & {W{e_gnt[0]}}) | (e_head[1*W +: W] & {W{e_gnt[1]}}) |
                      (e_head[2*W +: W] & {W{e_gnt[2]}}) | (e_head[3*W +: W] & {W{e_gnt[3]}});
    assign eject_conflict = ((e_req[0] + e_req[1] + e_req[2] + e_req[3]) >= 2);
    assign ovf_any = |e_ovf;
    assign unf_any = |e_unf;
    wire [7:0] e_occ0 = {{(8-CW){1'b0}}, e_cnt[0*CW +: CW]};
    wire [7:0] e_occ1 = {{(8-CW){1'b0}}, e_cnt[1*CW +: CW]};
    wire [7:0] e_occ2 = {{(8-CW){1'b0}}, e_cnt[2*CW +: CW]};
    wire [7:0] e_occ3 = {{(8-CW){1'b0}}, e_cnt[3*CW +: CW]};
    assign occ = e_occ0 + e_occ1 + e_occ2 + e_occ3;
endmodule
