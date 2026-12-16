`include "mq_defs.svh"
module tb_unit_arb;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_n; reg [4:0] req; reg adv; wire [4:0] gnt;
    mq_rr_arb #(.N(5)) dut (.clk(clk), .rst_n(rst_n), .req(req), .advance(adv), .grant(gnt));
    integer errors = 0, i, k; integer cnt [0:4]; reg [4:0] first;
    initial begin
        rst_n = 0; req = 0; adv = 0; repeat (2) @(negedge clk); rst_n = 1;
        for (i = 0; i < 5; i = i + 1) cnt[i] = 0;
        // 1) no request -> no grant
        @(negedge clk); if (gnt !== 5'd0) begin errors = errors + 1; $display("FAIL: grant without request"); end
        // 2) all request, always advance: fair rotation, one-hot
        req = 5'b11111; adv = 1;
        for (k = 0; k < 50; k = k + 1) begin
            @(negedge clk);
            if ((gnt & (gnt - 1)) != 0 || gnt == 0) begin errors = errors + 1; $display("FAIL: grant not one-hot"); end
            for (i = 0; i < 5; i = i + 1) if (gnt[i]) cnt[i] = cnt[i] + 1;
        end
        for (i = 0; i < 5; i = i + 1) if (cnt[i] != 10) begin errors = errors + 1; $display("FAIL: unfair: cnt[%0d]=%0d", i, cnt[i]); end
        // 3) lock: while !advance the grant must not change even if a different requester appears
        adv = 0; req = 5'b00100; @(negedge clk); first = gnt;
        req = 5'b11111; repeat (3) begin @(negedge clk); if (gnt !== first) begin errors = errors + 1; $display("FAIL: grant changed while stalled"); end end
        // 4) grant only to requesters
        adv = 1; for (k = 0; k < 40; k = k + 1) begin req = (k * 13 + 5) % 32; @(negedge clk); if ((gnt & ~req) != 0) begin errors = errors + 1; $display("FAIL: grant to non-requester"); end end
        if (errors == 0) $display("UNIT_ARB: PASS"); else $display("UNIT_ARB: FAIL");
        $finish;
    end
endmodule
