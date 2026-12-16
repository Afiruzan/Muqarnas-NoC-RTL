# Results policy

Do not put a number in the paper unless the corresponding log or generated statistics file exists. The following are different quantities and must not be compared as if identical:

- BookSim2 packet latency (cycles/packet)
- Accelerator layer latency (cycles/layer)
- FPGA throughput
- Reported silicon GOPS or measured power
- Synthesized area versus placed/routed area

A valid layer-level result should include workload ID, dimensions, MAC count, simulator/version, PE/multiplier count, precision, distribution/reduction bandwidth, buffer capacities, tiling/mapping, cycle count, and raw output. A valid NoC result should include packet/flit settings, routing, VC/buffer count, traffic pattern/injection rate, seed, and logs.

For complete Muqarnas-vs-accelerator-system results, the Muqarnas side still needs a trace generator for the selected DNN mapping. Until that is done, report NoC latency and accelerator layer cycles in separate tables.
