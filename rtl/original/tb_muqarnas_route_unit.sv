`timescale 1ns/1ps
module tb_muqarnas_route_unit;
    logic mesh16, axial16, diagonal16;
    logic [3:0] choice16;
    logic [4:0] cur16, dst16, next16;
    logic valid16, deliver16, err16;

    logic mesh256, axial256, diagonal256;
    logic [63:0] choice256;
    logic [8:0] cur256, dst256, next256;
    logic valid256, deliver256, err256;

    logic [7:0] pair_en;
    logic config_ok;

    muqarnas_route_unit #(.N_PES(16)) dut16 (
        .mesh_mode(mesh16), .axial_enable(axial16), .diagonal_enable(diagonal16),
        .diagonal_choice(choice16), .current_node_id(cur16), .destination_pe_id(dst16),
        .next_hop_valid(valid16), .deliver(deliver16), .route_error(err16), .next_hop_node_id(next16)
    );
    muqarnas_route_unit #(.N_PES(256)) dut256 (
        .mesh_mode(mesh256), .axial_enable(axial256), .diagonal_enable(diagonal256),
        .diagonal_choice(choice256), .current_node_id(cur256), .destination_pe_id(dst256),
        .next_hop_valid(valid256), .deliver(deliver256), .route_error(err256), .next_hop_node_id(next256)
    );
    muqarnas_config_guard #(.N_MOTIFS(4)) guard (
        .diagonal_enable_pair(pair_en), .config_valid(config_ok)
    );

    task automatic expect16(input integer c, input integer d, input integer expected,
                            input logic expected_valid, input logic expected_deliver);
        begin
            cur16 = c; dst16 = d; #1;
            if (err16 !== 1'b0 || valid16 !== expected_valid || deliver16 !== expected_deliver ||
                (expected_valid && next16 !== expected[4:0])) begin
                $display("16-PE fail: cur=%0d dst=%0d got next=%0d valid=%b deliver=%b err=%b expected=%0d",
                         c,d,next16,valid16,deliver16,err16,expected);
                $fatal(1);
            end
        end
    endtask

    task automatic expect256(input integer c, input integer d, input integer expected,
                             input logic expected_valid, input logic expected_deliver);
        begin
            cur256 = c; dst256 = d; #1;
            if (err256 !== 1'b0 || valid256 !== expected_valid || deliver256 !== expected_deliver ||
                (expected_valid && next256 !== expected[8:0])) begin
                $display("256-PE fail: cur=%0d dst=%0d got next=%0d valid=%b deliver=%b err=%b expected=%0d",
                         c,d,next256,valid256,deliver256,err256,expected);
                $fatal(1);
            end
        end
    endtask

    initial begin
        mesh16=0; axial16=0; diagonal16=0; choice16=4'b0000;
        cur16=0; dst16=0;
        mesh256=0; axial256=0; diagonal256=0; choice256=64'b0;
        cur256=0; dst256=0; pair_en=8'b0;
        #1;

        // 16 PE: local axial shortcut, main diagonal, orientation exclusion, hierarchy.
        axial16=1; expect16(0,1,1,1'b1,1'b0);
        axial16=0; diagonal16=1; choice16=4'b0000;
        expect16(0,5,5,1'b1,1'b0);
        choice16[0]=1'b1; expect16(0,5,16,1'b1,1'b0); // main diagonal now disabled
        expect16(1,4,4,1'b1,1'b0); // selected anti-diagonal is enabled
        diagonal16=0; choice16=4'b0000;
        expect16(0,15,16,1'b1,1'b0); // PE -> source domain
        expect16(16,15,20,1'b1,1'b0); // domain -> root
        expect16(20,15,19,1'b1,1'b0); // root -> destination domain
        expect16(19,15,15,1'b1,1'b0); // domain -> destination PE
        expect16(15,15,0,1'b0,1'b1);  // local ejection

        // Mesh-mode XY route starts by moving one column at a time.
        mesh16=1; expect16(0,15,1,1'b1,1'b0);

        // 256 PE: domain -> region -> root -> region -> domain -> PE.
        mesh256=0;
        expect256(0,255,256,1'b1,1'b0);
        expect256(256,255,272,1'b1,1'b0);
        expect256(272,255,276,1'b1,1'b0);
        expect256(276,255,275,1'b1,1'b0);
        expect256(275,255,271,1'b1,1'b0);
        expect256(271,255,255,1'b1,1'b0);
        expect256(255,255,0,1'b0,1'b1);

        // Mutual-exclusion guard.
        pair_en=8'b0000_0001; #1;
        if (config_ok !== 1'b1) $fatal(1,"legal diagonal config rejected");
        pair_en=8'b0000_0011; #1;
        if (config_ok !== 1'b0) $fatal(1,"crossing diagonals both enabled but config accepted");

        $display("PASS: route-unit directed checks and diagonal configuration guard.");
        $finish;
    end
endmodule
