`include "mq_defs.svh"
// Buffered NxN switch used for the 4 domain switches (NP=5: ports 0..3 = tiles, 4 = uplink to root)
// and for the root (NP=4: port d = domain d). Input-queued (FIFO per input), per-output round-robin
// arbitration, valid/ready on every port. Route is purely destination based (tree route).
module mq_switch #(
    parameter integer NP      = 5,
    parameter integer IS_ROOT = 0,
    parameter integer DOM     = 0,
    parameter integer DEPTH   = 4
) (
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire [NP-1:0]           in_valid,
    input  wire [NP*`MQ_W-1:0]     in_flit,
    output wire [NP-1:0]           in_ready,
    output wire [NP-1:0]           out_valid,
    output wire [NP*`MQ_W-1:0]     out_flit,
    input  wire [NP-1:0]           out_ready,
    output wire                    ovf_any,
    output wire                    unf_any,
    output wire [3:0]              conflict_cnt,   // #outputs with >=2 simultaneous requesters this cycle
    output wire [7:0]              occ             // total flits buffered
);
    `include "mq_funcs.svh"
    localparam integer W  = `MQ_W;
    localparam integer CW = $clog2(DEPTH) + 1;

    wire [NP-1:0]     f_full, f_empty, f_ovf, f_unf, pop;
    wire [NP*W-1:0]   f_head;
    wire [NP*CW-1:0]  f_cnt;
    wire [NP*NP-1:0]  req_m;      // index [o*NP + i]
    wire [NP*NP-1:0]  gnt_m;

    genvar gi, go;
    generate
        for (gi = 0; gi < NP; gi = gi + 1) begin : g_in
            wire [3:0] dst_pe = f_head[gi*W + 36 +: 4];
            wire [31:0] dst_dom = mq_dom(int'(dst_pe));
            wire [3:0] dst_loc = 4'(mq_loc(int'(dst_pe)));
            wire [3:0] want = (IS_ROOT != 0) ? dst_dom[3:0]
                                             : ((dst_dom == DOM) ? dst_loc[3:0] : 4'd4);
            mq_fifo #(.W(W), .DEPTH(DEPTH)) u_fifo (
                .clk(clk), .rst_n(rst_n),
                .push(in_valid[gi] & ~f_full[gi]), .din(in_flit[gi*W +: W]), .full(f_full[gi]),
                .pop(pop[gi]), .dout(f_head[gi*W +: W]), .empty(f_empty[gi]),
                .count(f_cnt[gi*CW +: CW]), .ovf(f_ovf[gi]), .unf(f_unf[gi]));
            assign in_ready[gi] = ~f_full[gi];
            wire [NP-1:0] col;
            for (go = 0; go < NP; go = go + 1) begin : g_req
                assign req_m[go*NP + gi] = ~f_empty[gi] & (want == go);
                assign col[go]           = gnt_m[go*NP + gi] & out_ready[go];
            end
            assign pop[gi] = |col;
        end
        for (go = 0; go < NP; go = go + 1) begin : g_out
            mq_rr_arb #(.N(NP)) u_arb (
                .clk(clk), .rst_n(rst_n), .req(req_m[go*NP +: NP]),
                .advance(out_ready[go]), .grant(gnt_m[go*NP +: NP]));
            assign out_valid[go] = |req_m[go*NP +: NP];
            reg [W-1:0] mux;
            integer k;
            always @* begin
                mux = {W{1'b0}};
                for (k = 0; k < NP; k = k + 1)
                    mux = mux | (f_head[k*W +: W] & {W{gnt_m[go*NP + k]}});
            end
            assign out_flit[go*W +: W] = mux;
        end
    endgenerate

    integer co, ci, rc, ck;
    reg [3:0] cc;
    reg [7:0] os;
    reg [7:0] cnt_ext;
    always @* begin
        cc = 4'd0;
        for (co = 0; co < NP; co = co + 1) begin
            rc = 0;
            for (ci = 0; ci < NP; ci = ci + 1)
                rc = rc + (req_m[co*NP + ci] ? 1 : 0);
            if (rc >= 2) cc = cc + 4'd1;
        end
        os = 8'd0;
        cnt_ext = 8'd0;
        for (ck = 0; ck < NP; ck = ck + 1) begin
            cnt_ext = {{(8-CW){1'b0}}, f_cnt[ck*CW +: CW]};
            os = os + cnt_ext;
        end
    end
    assign conflict_cnt = cc;
    assign occ          = os;
    assign ovf_any      = |f_ovf;
    assign unf_any      = |f_unf;
endmodule
