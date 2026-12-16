`timescale 1ns/1ps
// Exhaustive/near-exhaustive walk of the route unit (works on rtl/original or rtl/routing version).
// Reference ("spec") rules used here:
//   * a PE->PE hop is legal only inside one domain: axial = Manhattan distance 1 (needs axial_enable);
//     diagonal = pair inside ONE aligned 2x2 motif, orientation selected by diagonal_choice[motif];
//   * every walk must terminate with 'deliver' within the hop bound, and never raise route_error for legal ids.
module tb_route_exhaustive;
    reg mesh, ax, dg;
    reg [3:0]  ch16;   reg [63:0] ch256;
    reg [4:0]  c16, d16;   wire [4:0] n16;   wire v16, dl16, e16;
    reg [8:0]  c256, d256; wire [8:0] n256;  wire v256, dl256, e256;
    muqarnas_route_unit #(.N_PES(16)) u16 (.mesh_mode(mesh), .axial_enable(ax), .diagonal_enable(dg), .diagonal_choice(ch16),
        .current_node_id(c16), .destination_pe_id(d16), .next_hop_valid(v16), .deliver(dl16), .route_error(e16), .next_hop_node_id(n16));
    muqarnas_route_unit #(.N_PES(256)) u256 (.mesh_mode(mesh), .axial_enable(ax), .diagonal_enable(dg), .diagonal_choice(ch256),
        .current_node_id(c256), .destination_pe_id(d256), .next_hop_valid(v256), .deliver(dl256), .route_error(e256), .next_hop_node_id(n256));

    integer errors, illegal_edges, walks, undelivered, maxh16, maxh256;

    function integer domof; input integer N; input integer pe;
        integer side, ds, dps;
        begin side = (N == 16) ? 4 : 16; ds = (N == 16) ? 2 : 4; dps = side / ds;
              domof = ((pe / side) / ds) * dps + ((pe % side) / ds); end
    endfunction

    function integer edge_legal; input integer N; input integer a; input integer b; input integer axial; input integer diag; input [63:0] choice;
        integer side, ds, mpd, ar, ac, br, bc, dr, dc, lr, lc, mi, mn;
        begin
            side = (N == 16) ? 4 : 16; ds = (N == 16) ? 2 : 4; mpd = (ds/2)*(ds/2);
            ar = a / side; ac = a % side; br = b / side; bc = b % side;
            dr = (ar > br) ? ar - br : br - ar; dc = (ac > bc) ? ac - bc : bc - ac;
            edge_legal = 0;
            if (domof(N, a) == domof(N, b)) begin
                if (dr + dc == 1) edge_legal = axial;
                else if (dr == 1 && dc == 1) begin
                    lr = (ar < br) ? ar : br; lc = (ac < bc) ? ac : bc;
                    if ((lr % 2) == 0 && (lc % 2) == 0) begin
                        mi = domof(N, a) * mpd + ((lr % ds) / 2) * (ds / 2) + ((lc % ds) / 2);
                        mn = ((ar < br) && (ac < bc)) || ((ar > br) && (ac > bc));
                        edge_legal = diag && (((choice[mi] == 1'b0) && mn) || ((choice[mi] == 1'b1) && !mn));
                    end
                end
            end
        end
    endfunction

    // walk for 16 PEs. returns hops via global; sets errors
    integer hops, cur, nx, guard, done;
    task walk16(input integer s, input integer d);
        begin
            cur = s; hops = 0; done = 0; guard = 0;
            while (!done && guard < 10) begin
                c16 = cur; d16 = d; #1;
                if (e16) begin errors = errors + 1; $display("ERR16 route_error cur=%0d dst=%0d", cur, d); done = 1; end
                else if (dl16) done = 1;
                else if (!v16) begin errors = errors + 1; $display("ERR16 no valid hop cur=%0d dst=%0d", cur, d); done = 1; end
                else begin
                    nx = n16;
                    if (!mesh && cur < 16 && nx < 16 && !edge_legal(16, cur, nx, ax, dg, {60'd0, ch16})) begin
                        illegal_edges = illegal_edges + 1; errors = errors + 1;
                        if (illegal_edges < 5) $display("ILLEGAL16 edge %0d->%0d ax=%0d dg=%0d ch=%h", cur, nx, ax, dg, ch16);
                    end
                    cur = nx; hops = hops + 1;
                end
                guard = guard + 1;
            end
            walks = walks + 1;
            if (!(done && cur == d)) begin
                if (!(cur == d && done)) begin undelivered = undelivered + 1; errors = errors + 1; $display("UNDELIVERED16 %0d->%0d", s, d); end
            end
            if (hops > maxh16) maxh16 = hops;
        end
    endtask

    task walk256(input integer s, input integer d);
        begin
            cur = s; hops = 0; done = 0; guard = 0;
            while (!done && guard < 12) begin
                c256 = cur; d256 = d; #1;
                if (e256) begin errors = errors + 1; $display("ERR256 route_error cur=%0d dst=%0d", cur, d); done = 1; end
                else if (dl256) done = 1;
                else if (!v256) begin errors = errors + 1; $display("ERR256 no valid hop cur=%0d dst=%0d", cur, d); done = 1; end
                else begin
                    nx = n256;
                    if (!mesh && cur < 256 && nx < 256 && !edge_legal(256, cur, nx, ax, dg, ch256)) begin
                        illegal_edges = illegal_edges + 1; errors = errors + 1;
                        if (illegal_edges < 5) $display("ILLEGAL256 edge %0d->%0d ax=%0d dg=%0d", cur, nx, ax, dg);
                    end
                    cur = nx; hops = hops + 1;
                end
                guard = guard + 1;
            end
            walks = walks + 1;
            if (!(done && cur == d)) begin undelivered = undelivered + 1; errors = errors + 1; $display("UNDELIVERED256 %0d->%0d", s, d); end
            if (hops > maxh256) maxh256 = hops;
        end
    endtask

    integer s, d, a_i, g_i, c_i, sd, k;
    reg [63:0] pat256 [0:3];
    initial begin
        errors = 0; illegal_edges = 0; walks = 0; undelivered = 0; maxh16 = 0; maxh256 = 0; mesh = 0;
        pat256[0] = 64'h0; pat256[1] = ~64'h0; pat256[2] = 64'h5555555555555555; pat256[3] = 64'hAAAAAAAAAAAAAAAA;
        // 16 PE: full cross product of all configuration inputs
        for (a_i = 0; a_i < 2; a_i = a_i + 1) for (g_i = 0; g_i < 2; g_i = g_i + 1) for (c_i = 0; c_i < 16; c_i = c_i + 1) begin
            ax = a_i; dg = g_i; ch16 = c_i; ch256 = 64'd0;
            for (s = 0; s < 16; s = s + 1) for (d = 0; d < 16; d = d + 1) walk16(s, d);
        end
        if (maxh16 > 4) begin errors = errors + 1; $display("FAIL: 16-PE hop bound exceeded (%0d)", maxh16); end
        // 256 PE: 4 (axial,diag) combos x 4 choice patterns, all sources, destinations sampled with stride 3
        for (a_i = 0; a_i < 2; a_i = a_i + 1) for (g_i = 0; g_i < 2; g_i = g_i + 1) for (c_i = 0; c_i < 4; c_i = c_i + 1) begin
            ax = a_i; dg = g_i; ch256 = pat256[c_i]; ch16 = 4'd0;
            for (s = 0; s < 256; s = s + 1) for (d = 0; d < 256; d = d + 3) walk256(s, d);
        end
        if (maxh256 > 6) begin errors = errors + 1; $display("FAIL: 256-PE hop bound exceeded (%0d)", maxh256); end
        // mesh mode: hop count must equal Manhattan distance
        mesh = 1; ax = 0; dg = 0; ch16 = 0; ch256 = 0;
        for (s = 0; s < 16; s = s + 1) for (d = 0; d < 16; d = d + 1) begin
            walk16(s, d);
            sd = ((s/4 > d/4) ? (s/4 - d/4) : (d/4 - s/4)) + ((s%4 > d%4) ? (s%4 - d%4) : (d%4 - s%4));
            if (hops != sd) begin errors = errors + 1; $display("MESH16 hop mismatch %0d->%0d hops=%0d manhattan=%0d", s, d, hops, sd); end
        end
        mesh = 0;
        // out-of-range handling
        ax = 1; dg = 1; ch16 = 0;
        c16 = 3;  d16 = 16; #1; if (!e16) begin errors = errors + 1; $display("FAIL: dst=16 not flagged"); end
        c16 = 21; d16 = 3;  #1; if (!e16) begin errors = errors + 1; $display("FAIL: cur>ROOT not flagged"); end
        mesh = 1; c16 = 16; d16 = 3; #1; if (!e16) begin errors = errors + 1; $display("FAIL: mesh with switch node not flagged"); end
        mesh = 0;
        $display("ROUTE_EXH: walks=%0d undelivered=%0d illegal_direct_edges=%0d errors=%0d", walks, undelivered, illegal_edges, errors);
        if (errors == 0) $display("ROUTE_EXH: PASS"); else $display("ROUTE_EXH: FAIL");
        $finish;
    end
endmodule
