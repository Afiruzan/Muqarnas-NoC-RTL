`include "mq_defs.svh"
module tb_unit_fifo;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_n, push, pop; reg [7:0] din; wire [7:0] dout; wire full, empty, ovf, unf; wire [2:0] count;
    mq_fifo #(.W(8), .DEPTH(4)) dut (.clk(clk), .rst_n(rst_n), .push(push), .din(din), .full(full),
        .pop(pop), .dout(dout), .empty(empty), .count(count), .ovf(ovf), .unf(unf));
    integer errors = 0, i;
    task chk(input cond, input [8*40-1:0] msg); begin if (!cond) begin errors = errors + 1; $display("FAIL: %0s", msg); end end endtask
    initial begin
        rst_n = 0; push = 0; pop = 0; din = 0; repeat (3) @(negedge clk); rst_n = 1; @(negedge clk);
        chk(empty && !full && count == 0, "empty after reset");
        // pop on empty -> unf flagged, no state change
        pop = 1; #1; chk(unf, "underflow flag"); @(negedge clk); pop = 0; chk(empty, "still empty");
        // fill 4
        for (i = 0; i < 4; i = i + 1) begin push = 1; din = 8'hA0 + i; @(negedge clk); end
        push = 0; chk(full && count == 4, "full after 4 pushes");
        // push on full -> ovf flagged, data not overwritten
        push = 1; din = 8'hEE; #1; chk(ovf, "overflow flag"); @(negedge clk); push = 0; chk(count == 4, "count unchanged on overflow attempt");
        // FWFT order
        for (i = 0; i < 4; i = i + 1) begin chk(dout == 8'hA0 + i, "FIFO order"); pop = 1; @(negedge clk); end
        pop = 0; chk(empty, "empty after drain");
        // simultaneous push+pop at count 1
        push = 1; din = 8'h11; @(negedge clk); push = 1; pop = 1; din = 8'h22; @(negedge clk); push = 0; pop = 0;
        chk(count == 1 && dout == 8'h22, "push+pop same cycle");
        if (errors == 0) $display("UNIT_FIFO: PASS"); else $display("UNIT_FIFO: FAIL");
        $finish;
    end
endmodule
