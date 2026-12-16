# Muqarnas-NoC Technical Guide

## 1. Scope and implementation status

This guide describes the source currently present in the repository. The primary synthesizable top-level network is **muqarnas_noc16**, a 16-processing-element (16-PE) implementation. The repository also contains a parameterized routing-decision unit and historical research material. Those items must not be mistaken for a complete 256-PE RTL network.

The implementation and experiments are organized into distinct layers:

1. **Synthesizable RTL** under **rtl/**.
2. **SystemVerilog verification** under **tb/**.
3. **RTL experiment automation** under **scripts/** and **config/**.
4. **Cycle-level Python model** under **scripts/model_noc_cycle.py**.
5. **BookSim2/BST benchmark package** under **benchmark/muqarnas_benchmark/**.
6. **Results and provenance** under **results/** and **provenance/**.

A result is meaningful only together with its simulator, source revision, configuration, traffic, seed, and measurement definition.

## 2. Current 16-PE network

### 2.1 Hierarchy

The top-level module **rtl/top/muqarnas_noc16.sv** instantiates:

- 16 terminal PE/router tiles (mq_tile), arranged as a 4×4 PE grid;
- four regional/domain switches (mq_switch, each configured with five ports);
- one root switch (mq_switch, configured with four ports).

Each domain contains a 2×2 group of PEs. A domain switch has four tile-facing ports and one uplink/downlink port to the root. The root switch connects the four domains. The always-present hierarchical path is therefore:

    source tile → source domain switch → root switch → destination domain switch → destination tile

A tile is terminal-only: it injects packets and ejects packets, but does not act as an intermediate forwarding router for transit traffic.

### 2.2 Configurable intra-domain links

The current top-level RTL uses a 24-bit configuration input, cfg_in[23:0], divided into four six-bit domain fields. For each domain, the six bits select the following possible pairwise connections among its four local tiles:

| Bit within domain | Connection |
|---:|---|
| 0 | H: local tile 0 ↔ 1 |
| 1 | H: local tile 2 ↔ 3 |
| 2 | V: local tile 0 ↔ 2 |
| 3 | V: local tile 1 ↔ 3 |
| 4 | Main diagonal: local tile 0 ↔ 3 |
| 5 | Anti-diagonal: local tile 1 ↔ 2 |

The RTL rejects a configuration that enables both diagonals in the same domain. A legal configuration is staged and committed only when no tile is holding a stalled packet (valid && !ready), preventing the output selection of a presented packet from changing while it is waiting.

The top-level wiring exposes three lateral channels per tile (H, V, D). The selected link is a same-domain, single-hop path from an injecting tile to its destination tile. If that path is not selected or the destination is outside the source domain, the tile uses the hierarchical tree path.

**Important distinction:** the current RTL has 24 configuration bits (six possible pair links per domain), not a 16-bit express-link configuration. Use the actual RTL interface and bit mapping above when describing or configuring this revision.

### 2.3 Tile behavior

The tile module is **rtl/router/mq_tile.sv**.

- It validates the source and destination fields of an injected flit. Self-send and a source field that does not match the tile ID are treated as illegal injection.
- It chooses the tree uplink by default.
- For a same-domain destination, it can select one of the enabled H, V, or D direct links according to the local-coordinate difference.
- It has four inbound ejection channels: one tree input and three lateral inputs.
- A round-robin arbiter selects among non-empty ejection FIFOs.
- FIFO overflow/underflow indicators and occupancy are exposed for checking.

### 2.4 Switch behavior

The switch module is **rtl/router/mq_switch.sv**.

- It is an input-queued switch with one FIFO per input port.
- The four domain switches use NP=5; the root uses NP=4.
- Destination PE ID is decoded into a domain and a local tile.
- A domain switch sends traffic either to a local tile port or to its root-facing port.
- The root switch selects the destination domain.
- Each output has a round-robin arbiter.
- The arbiter retains a grant while the selected output is not ready, then advances after a successful transfer.
- Occupancy, conflict, overflow, and underflow status are aggregated.

### 2.5 FIFO and arbiter

- **rtl/common/mq_fifo.sv**: synchronous first-word-fall-through FIFO. The default network depth is four entries. The implementation expects push/pop to be handshake-qualified; overflow and underflow flags indicate protocol misuse.
- **rtl/common/mq_rr_arb.sv**: round-robin arbiter with grant locking while a granted requester is stalled. The pointer advances when the granted transfer is accepted.

### 2.6 Endpoint and packet format

**rtl/endpoint/mq_pe_endpoint.sv** is a transparent valid/ready endpoint with transmit and receive handshake counters. Traffic generation and packet checking are performed in the testbench, not in this synthesizable endpoint.

The shared definition in **rtl/common/mq_defs.svh** sets MQ_W=40. The current single-flit packet layout is:

| Bits | Field |
|---|---|
| [39:36] | Destination PE ID |
| [35:32] | Source PE ID |
| [31:16] | Packet ID |
| [15:0] | Payload |

Packet ID zero is reserved and is not a legal packet ID in the testbench.

## 3. Routing-decision RTL and 256-PE scope

The repository retains **rtl/original/muqarnas_route_unit.sv** and a working copy under **rtl/routing/**. This is a **routing-decision unit**, not the complete buffered 256-PE NoC datapath. Its parameters include 16-PE and 256-PE routing cases. The exhaustive testbench in **tb/tb_route_exhaustive.sv** exercises both parameterizations and checks legal walks and delivery.

Do not describe the presence of a 256-PE route-unit test as proof that a complete 256-PE RTL network has been implemented, synthesized, or measured.

## 4. Verification structure

The primary full-network testbench is **tb/tb_muqarnas_noc16.sv**. It includes a scoreboard, generated traffic patterns, packet-integrity and destination checks, handshake protocol checkers, and latency bookkeeping. Its source comment defines the reported network latency as cycles from the TX handshake (network acceptance) to the RX handshake at the destination PE; source-queueing delay is excluded from that particular latency measure.

Other testbenches cover the route unit, FIFO, arbiter, and open-loop full-network traffic. See [Reproducibility](REPRODUCIBILITY.md) for commands and [Validation and limitations](VALIDATION_AND_LIMITATIONS.md) for interpretation.

## 5. Technology-independent synthesis

**synthesis/synth_generic.ys** reads the current 16-PE RTL, checks hierarchy, runs generic synthesis, checks the netlist, writes a generic Verilog netlist, and records Yosys statistics.

This is a technology-independent synthesis flow. It does **not** by itself establish standard-cell area, routed timing, power, energy, or PPA in a target process. Such claims require a documented technology library, constraints, tool versions, and a physical implementation/measurement flow.

## 6. Related documentation

- [Reproducibility and execution](REPRODUCIBILITY.md)
- [Results and methodology](RESULTS_AND_METHODOLOGY.md)
- [Repository map](REPOSITORY_MAP.md)
- [Validation and limitations](VALIDATION_AND_LIMITATIONS.md)
- [راهنمای فارسی](USER_GUIDE_FA.md)
