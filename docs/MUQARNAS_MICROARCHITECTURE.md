# Muqarnas-NoC RTL Microarchitecture

![Detailed RTL microarchitecture](MUQARNAS_MICROARCHITECTURE.svg)

This figure documents the internal datapaths and control of the current 16-PE RTL implementation.

## 1. PE/router tile: `mq_tile`

### Injection
- The tile checks the injected packet header: source must match the injecting PE and destination must not be the same PE.
- For a destination in the same domain, the tile computes the local-position XOR and selects one eligible configured lateral channel (H, V, or D).
- Otherwise, or when the matching local link is disabled, the packet uses the tree uplink.
- The selected output's ready signal participates in the PE-side `tx_ready` handshake. An invalid injection is consumed and raises `err_pulse`.

### Ejection
- Four independent input channels are buffered: tree plus three lateral channels.
- Each channel has its own synchronous FWFT FIFO (`mq_fifo`).
- A four-request round-robin arbiter selects one non-empty FIFO head for the PE receive interface.
- The arbiter advances only when `rx_ready` is asserted. If the receiver stalls, the arbiter locks the selected grant to keep the presented flit stable.
- The tile exposes occupancy, overflow, underflow and simultaneous-ejection-request status.

## 2. Buffered switch: `mq_switch`

- Every input port has an independent FIFO.
- The destination field is decoded from the FIFO head. The root switch selects a domain output; a domain switch selects one of its four local PE outputs or its root-facing uplink.
- The request matrix is indexed as `req_m[output * NP + input]`.
- Each output has its own N-way round-robin arbiter. The selected input FIFO is popped only when that output's ready handshake completes.
- If an output is not ready, the arbiter locks the selected requester so the output flit remains stable.
- The domain switch uses `NP=5`; the root switch uses `NP=4`.

## 3. FIFO implementation: `mq_fifo`

The FIFO is synchronous, first-word-fall-through (FWFT), and parameterized by width and depth. The default network depth is four, but `DEPTH` is a module parameter. Push/pop are handshake-qualified by their callers; overflow and underflow flags identify protocol violations.

## 4. Run-time configuration: `muqarnas_noc16`

- `cfg_in[23:0]` contains six candidate-link enables per domain: H(loc0–loc1), H(loc2–loc3), V(loc0–loc2), V(loc1–loc3), main diagonal(loc0–loc3), anti-diagonal(loc1–loc2).
- Enabling both diagonal alternatives in the same domain is rejected.
- A legal write is staged as pending. The active configuration is committed only when no tile has a stalled injection (`tx_valid && !tx_ready`), preventing a waiting packet from changing egress channel.
- Status aggregation includes error count, occupancy, conflict-cycle count, overflow/underflow and network-empty indication.

## 5. RTL source files

- `rtl/top/muqarnas_noc16.sv`
- `rtl/router/mq_tile.sv`
- `rtl/router/mq_switch.sv`
- `rtl/common/mq_fifo.sv`
- `rtl/common/mq_rr_arb.sv`

The diagram is a functional RTL block diagram. It does not claim physical placement, timing closure, power, or post-layout area. For publication, pair it with the top-level 16-PE topology figure and state the actual `DEPTH` and `cfg_active` used in each experiment.
