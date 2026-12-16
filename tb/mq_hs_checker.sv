`include "mq_defs.svh"
// Protocol checker (procedural equivalent of an SVA property):
//   if valid && !ready in cycle n then in cycle n+1 valid must still be 1 AND the flit must be unchanged.
module mq_hs_checker #(parameter integer N = 1, parameter integer W = `MQ_W) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire [N-1:0]       valid,
    input  wire [N*W-1:0]     flit,
    input  wire [N-1:0]       ready,
    output reg  [31:0]        violations
);
    reg [N-1:0]   pv, pr;
    reg [N*W-1:0] pf;
    integer i, nv;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pv <= {N{1'b0}}; pr <= {N{1'b0}}; pf <= {(N*W){1'b0}}; violations <= 32'd0;
        end else begin
            nv = 0;
            for (i = 0; i < N; i = i + 1)
                if (pv[i] && !pr[i])
                    if (!valid[i] || (flit[i*W +: W] !== pf[i*W +: W])) nv = nv + 1;
            violations <= violations + nv;
            pv <= valid; pr <= ready; pf <= flit;
        end
    end
endmodule
