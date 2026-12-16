# Muqarnas-NoC Architecture (16-PE RTL)

![Muqarnas-NoC 16-PE hierarchical architecture](MUQARNAS_ARCHITECTURE.svg)

**Figure:** RTL-grounded block-level view of the active `muqarnas_noc16` implementation. The SVG is a scalable vector graphic and can be used in documentation and vector-capable publication workflows.

## Architecture summary

- 16 terminal PE/router tiles arranged as four domains (A–D), each containing four local positions (0–3).
- One root switch with four domain-facing ports.
- Four regional domain switches, each with four PE-facing ports and one root-facing uplink.
- The permanent tree backbone consists of four root-to-domain connections and sixteen domain-switch-to-tile connections (20 bidirectional connections in total).
- Each domain exposes six candidate single-hop local pair links: two horizontal, two vertical, and two diagonal.
- The local-link configuration is 24 bits in total (six bits per domain). The two diagonal alternatives in a domain are mutually exclusive in the RTL configuration check.
- Tiles are terminal-only: they inject packets and eject packets; they do not forward transit traffic. A locally injected packet uses a configured direct link only when its destination is in the same domain and the corresponding link is enabled; otherwise it uses the tree uplink.

## Local-link bit assignment

For domain `d`, bits `cfg_in[d*6 +: 6]` are assigned as follows:

| Bit | Candidate pair | Type |
|---:|---|---|
| 0 | loc 0 ↔ loc 1 | Horizontal |
| 1 | loc 2 ↔ loc 3 | Horizontal |
| 2 | loc 0 ↔ loc 2 | Vertical |
| 3 | loc 1 ↔ loc 3 | Vertical |
| 4 | loc 0 ↔ loc 3 | Main diagonal |
| 5 | loc 1 ↔ loc 2 | Anti-diagonal |

Bits 4 and 5 cannot both be set in the same domain. The diagram shows all six *candidate* local connections; it does not imply that all are enabled simultaneously.

## RTL source of truth

This figure was prepared against the following active RTL files:

- `rtl/top/muqarnas_noc16.sv`
- `rtl/router/mq_switch.sv`
- `rtl/router/mq_tile.sv`

The drawing is a block-level architecture view, not a physical floorplan, timing diagram, or claim of a fully enabled all-links topology. For experiments, report the actual `cfg_in` setting and distinguish RTL measurements from model-only or external simulator results.

## Vector artwork

The accompanying `MUQARNAS_ARCHITECTURE.svg` is the primary high-resolution vector asset. It can be opened in a browser or edited in vector-graphics software. It remains sharp when scaled; raster export resolution can be selected at the point of use.
