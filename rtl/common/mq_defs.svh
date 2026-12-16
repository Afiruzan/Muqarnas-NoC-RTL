// Muqarnas-NoC (working copy) -- shared definitions. DESIGN DECISIONS (not original project spec):
//   Single-flit packet, 40 bits: [39:36] dst PE id, [35:32] src PE id, [31:16] pid, [15:0] payload.
//   pid == 0 is reserved (never used by a legal packet).
`ifndef MQ_DEFS_SVH
`define MQ_DEFS_SVH
`timescale 1ns/1ps
`define MQ_W 40
`endif
