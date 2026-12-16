`include "mq_defs.svh"
// Synchronous FWFT FIFO, DEPTH must be a power of two (>=2). push/pop are expected to be handshake-qualified
// by the caller; ovf/unf flag a protocol bug (push while full / pop while empty) and must stay 0.
module mq_fifo #(parameter integer W = `MQ_W, parameter integer DEPTH = 4) (
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     push,
    input  wire [W-1:0]             din,
    output wire                     full,
    input  wire                     pop,
    output wire [W-1:0]             dout,
    output wire                     empty,
    output wire [$clog2(DEPTH):0]   count,
    output wire                     ovf,
    output wire                     unf
);
    localparam integer AW = $clog2(DEPTH);
    localparam [AW:0] DEPTH_COUNT = (AW+1)'(DEPTH);
    reg [W-1:0] mem [0:DEPTH-1];
    reg [AW:0]  wr, rd;
    assign count = wr - rd;
    assign empty = (count == 0);
    assign full  = (count == DEPTH_COUNT);
    assign dout  = mem[rd[AW-1:0]];
    assign ovf   = push & full;
    assign unf   = pop & empty;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr <= {(AW+1){1'b0}};
            rd <= {(AW+1){1'b0}};
        end else begin
            if (push && !full) begin
                mem[wr[AW-1:0]] <= din;
                wr <= wr + 1'b1;
            end
            if (pop && !empty) rd <= rd + 1'b1;
        end
    end
endmodule
