// Muqarnas-NoC routing decision unit (SystemVerilog-2012, synthesizable).
// This is route-selection RTL, not a complete buffered router datapath.
module muqarnas_route_unit #(
    parameter integer N_PES = 16,
    parameter integer N_DOMAINS = (N_PES == 16) ? 4 : 16,
    parameter integer N_REGIONS = (N_PES == 16) ? 0 : 4,
    parameter integer ID_W = (N_PES == 16) ? 5 : 9,
    parameter integer N_MOTIFS = (N_PES == 16) ? 4 : 64
) (
    input  logic                  mesh_mode,
    input  logic                  axial_enable,
    input  logic                  diagonal_enable,
    input  logic [N_MOTIFS-1:0]   diagonal_choice, // 0=main diagonal, 1=anti-diagonal
    input  logic [ID_W-1:0]       current_node_id,
    input  logic [ID_W-1:0]       destination_pe_id,
    output logic                  next_hop_valid,
    output logic                  deliver,
    output logic                  route_error,
    output logic [ID_W-1:0]       next_hop_node_id
);
    localparam integer SIDE = (N_PES == 16) ? 4 : 16;
    localparam integer DOMAIN_SIZE = (N_PES == 16) ? 2 : 4;
    localparam integer DOMAINS_PER_SIDE = SIDE / DOMAIN_SIZE;
    localparam integer MOTIFS_PER_DOMAIN = (DOMAIN_SIZE/2) * (DOMAIN_SIZE/2);
    localparam integer ROOT_ID = N_PES + N_DOMAINS + N_REGIONS;

    integer cur, dst, c_row, c_col, d_row, d_col;
    integer cur_dom, dst_dom, cur_reg, dst_reg;
    integer row_delta, col_delta, low_row, low_col;
    integer dom_row, dom_col, local_motif_row, local_motif_col, motif_index;
    integer main_diag;
    logic direct_active;

    function automatic integer domain_of(input integer pe_id);
        integer rr, cc;
        begin
            rr = pe_id / SIDE;
            cc = pe_id % SIDE;
            domain_of = (rr / DOMAIN_SIZE) * DOMAINS_PER_SIDE + (cc / DOMAIN_SIZE);
        end
    endfunction

    function automatic integer region_of_domain(input integer domain_id);
        integer rr, cc;
        begin
            rr = domain_id / DOMAINS_PER_SIDE;
            cc = domain_id % DOMAINS_PER_SIDE;
            // Four regions, each covering a 2x2 group of domains in the 256-PE case.
            region_of_domain = (rr / 2) * 2 + (cc / 2);
        end
    endfunction

    always_comb begin
        next_hop_valid   = 1'b0;
        deliver          = 1'b0;
        route_error      = 1'b0;
        next_hop_node_id = '0;
        direct_active    = 1'b0;

        cur = current_node_id;
        dst = destination_pe_id;
        c_row = 0; c_col = 0; d_row = 0; d_col = 0;
        cur_dom = 0; dst_dom = 0; cur_reg = 0; dst_reg = 0;
        row_delta = 0; col_delta = 0; low_row = 0; low_col = 0;
        dom_row = 0; dom_col = 0; local_motif_row = 0; local_motif_col = 0;
        motif_index = 0; main_diag = 0;

        if ((N_PES != 16) && (N_PES != 256)) begin
            route_error = 1'b1;
        end else if ((dst < 0) || (dst >= N_PES) || (cur < 0) || (cur > ROOT_ID)) begin
            route_error = 1'b1;
        end else begin
            dst_dom = domain_of(dst);
            dst_reg = region_of_domain(dst_dom);

            if (mesh_mode) begin
                if (cur >= N_PES) begin
                    route_error = 1'b1;
                end else if (cur == dst) begin
                    deliver = 1'b1;
                end else begin
                    c_row = cur / SIDE;
                    c_col = cur % SIDE;
                    d_row = dst / SIDE;
                    d_col = dst % SIDE;
                    // Deterministic XY: move in columns first, then rows.
                    if (c_col < d_col)
                        next_hop_node_id = cur + 1;
                    else if (c_col > d_col)
                        next_hop_node_id = cur - 1;
                    else if (c_row < d_row)
                        next_hop_node_id = cur + SIDE;
                    else
                        next_hop_node_id = cur - SIDE;
                    next_hop_valid = 1'b1;
                end
            end else if (cur < N_PES) begin
                if (cur == dst) begin
                    deliver = 1'b1;
                end else begin
                    cur_dom = domain_of(cur);
                    if (cur_dom == dst_dom) begin
                        c_row = cur / SIDE; c_col = cur % SIDE;
                        d_row = dst / SIDE; d_col = dst % SIDE;
                        row_delta = (c_row > d_row) ? (c_row-d_row) : (d_row-c_row);
                        col_delta = (c_col > d_col) ? (c_col-d_col) : (d_col-c_col);
                        if (axial_enable && ((row_delta + col_delta) == 1))
                            direct_active = 1'b1;
                        if (diagonal_enable && (row_delta == 1) && (col_delta == 1)) begin
                            low_row = (c_row < d_row) ? c_row : d_row;
                            low_col = (c_col < d_col) ? c_col : d_col;
                            // FIX-1 (see CHANGELOG.md): a diagonal link exists only inside ONE aligned
                            // 2x2 motif. Without this check, in 256-PE mode a diagonal pair straddling
                            // two motifs (e.g. PE17->PE34) is aliased onto motif 0's choice bit.
                            if (((low_row % 2) == 0) && ((low_col % 2) == 0)) begin
                            dom_row = low_row / DOMAIN_SIZE;
                            dom_col = low_col / DOMAIN_SIZE;
                            cur_dom = dom_row * DOMAINS_PER_SIDE + dom_col;
                            local_motif_row = (low_row - dom_row*DOMAIN_SIZE) / 2;
                            local_motif_col = (low_col - dom_col*DOMAIN_SIZE) / 2;
                            motif_index = cur_dom*MOTIFS_PER_DOMAIN + local_motif_row*(DOMAIN_SIZE/2) + local_motif_col;
                            main_diag = (((c_row < d_row) && (c_col < d_col)) ||
                                         ((c_row > d_row) && (c_col > d_col)));
                            if (motif_index < N_MOTIFS) begin
                                if (((diagonal_choice[motif_index] == 1'b0) && main_diag) ||
                                    ((diagonal_choice[motif_index] == 1'b1) && !main_diag))
                                    direct_active = 1'b1;
                            end
                            end // FIX-1 alignment check
                        end
                    end
                    if (direct_active)
                        next_hop_node_id = dst;
                    else
                        next_hop_node_id = N_PES + domain_of(cur);
                    next_hop_valid = 1'b1;
                end
            end else if (cur < (N_PES + N_DOMAINS)) begin
                cur_dom = cur - N_PES;
                if (cur_dom == dst_dom)
                    next_hop_node_id = dst;
                else if (N_PES == 16)
                    next_hop_node_id = ROOT_ID;
                else
                    next_hop_node_id = N_PES + N_DOMAINS + region_of_domain(cur_dom);
                next_hop_valid = 1'b1;
            end else if (cur < (N_PES + N_DOMAINS + N_REGIONS)) begin
                cur_reg = cur - (N_PES + N_DOMAINS);
                if (cur_reg == dst_reg)
                    next_hop_node_id = N_PES + dst_dom;
                else
                    next_hop_node_id = ROOT_ID;
                next_hop_valid = 1'b1;
            end else if (cur == ROOT_ID) begin
                if (N_PES == 16)
                    next_hop_node_id = N_PES + dst_dom;
                else
                    next_hop_node_id = N_PES + N_DOMAINS + dst_reg;
                next_hop_valid = 1'b1;
            end else begin
                route_error = 1'b1;
            end
        end
    end
endmodule

// Configuration legality guard: each crossing 2x2 motif contains two candidate
// diagonal enable bits; asserting both is forbidden. A deployed config register
// may use one orientation bit instead, which makes the constraint structural.
module muqarnas_config_guard #(
    parameter integer N_MOTIFS = 4
) (
    input  logic [2*N_MOTIFS-1:0] diagonal_enable_pair,
    output logic                  config_valid
);
    integer i;
    always_comb begin
        config_valid = 1'b1;
        for (i = 0; i < N_MOTIFS; i = i + 1) begin
            if (diagonal_enable_pair[2*i] && diagonal_enable_pair[2*i+1])
                config_valid = 1'b0;
        end
    end
endmodule
