`include "mq_defs.svh"
// Minimal PE network endpoint: transparent valid/ready pass-through plus handshake counters.
// (Traffic generation and checking live in the testbench, not in synthesizable RTL.)
module mq_pe_endpoint #(parameter integer PE = 0) (
    input  wire                clk,
    input  wire                rst_n,
    input  wire                app_tx_valid,
    input  wire [`MQ_W-1:0]    app_tx_flit,
    output wire                app_tx_ready,
    output wire                net_tx_valid,
    output wire [`MQ_W-1:0]    net_tx_flit,
    input  wire                net_tx_ready,
    input  wire                net_rx_valid,
    input  wire [`MQ_W-1:0]    net_rx_flit,
    output wire                net_rx_ready,
    output wire                app_rx_valid,
    output wire [`MQ_W-1:0]    app_rx_flit,
    input  wire                app_rx_ready,
    output reg  [31:0]         tx_count,
    output reg  [31:0]         rx_count
);
    assign net_tx_valid = app_tx_valid;
    assign net_tx_flit  = app_tx_flit;
    assign app_tx_ready = net_tx_ready;
    assign app_rx_valid = net_rx_valid;
    assign app_rx_flit  = net_rx_flit;
    assign net_rx_ready = app_rx_ready;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin tx_count <= 32'd0; rx_count <= 32'd0; end
        else begin
            if (app_tx_valid && net_tx_ready) tx_count <= tx_count + 32'd1;
            if (net_rx_valid && app_rx_ready) rx_count <= rx_count + 32'd1;
        end
    end
endmodule
