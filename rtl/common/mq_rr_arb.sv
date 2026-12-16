`include "mq_defs.svh"

module mq_rr_arb #(parameter integer N = 4) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [N-1:0] req,
    input  wire         advance,
    output reg  [N-1:0] grant
);
    localparam integer PW = (N > 1) ? $clog2(N) : 1;
    localparam integer N_W = PW + 1;
    localparam [N_W-1:0] N_EXT = N_W'(N);
    localparam [PW-1:0] LAST_IDX = PW'(N - 1);

    reg [PW-1:0] ptr;
    reg          locked;
    reg [PW-1:0] lidx;

    integer i;
    reg [PW:0] scan_idx;
    reg [PW-1:0] idx;
    reg [PW-1:0] gidx;
    reg found;

    always @* begin
        i = 0;
        idx = '0;
        scan_idx = '0;
        grant = {N{1'b0}};
        found = 1'b0;
        gidx = '0;

        if (locked && req[lidx]) begin
            grant[lidx] = 1'b1;
            found = 1'b1;
            gidx = lidx;
        end else begin
            for (i = 0; i < N; i = i + 1) begin
                scan_idx = {1'b0, ptr} + i[PW:0];
                if (scan_idx >= N_EXT)
                    scan_idx = scan_idx - N_EXT;
                idx = scan_idx[PW-1:0];
                if (!found && req[idx]) begin
                    grant[idx] = 1'b1;
                    found = 1'b1;
                    gidx = idx;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ptr    <= {PW{1'b0}};
            locked <= 1'b0;
            lidx   <= {PW{1'b0}};
        end else begin
            if (found && advance) begin
                if (gidx == LAST_IDX)
                    ptr <= {PW{1'b0}};
                else
                    ptr <= gidx + 1'b1;
                locked <= 1'b0;
            end else if (found && !advance) begin
                locked <= 1'b1;
                lidx   <= gidx;
            end else begin
                locked <= 1'b0;
            end
        end
    end
endmodule
