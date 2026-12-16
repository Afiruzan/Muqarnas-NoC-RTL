# Muqarnas-NoC Run-time Reconfiguration Protocol

![Run-time reconfiguration protocol](MUQARNAS_RECONFIGURATION_PROTOCOL.svg)

## RTL-grounded behavior

The protocol is implemented in the configuration section of `rtl/top/muqarnas_noc16.sv`.

1. **Reset:** `cfg_reg`, `cfg_next`, and `cfg_pend` are cleared. The initial active configuration is therefore tree-only.
2. **Request validation:** when `cfg_we` is asserted, the combinational validator checks each domain's two diagonal bits. If both are set in any one domain, `cfg_reject` is asserted and the request is not staged.
3. **Staging:** a legal write copies `cfg_in` into `cfg_next` and sets `cfg_pend`. The active word `cfg_reg` is not changed by staging.
4. **Safe commit condition:** `any_stalled = |(tx_valid & ~tx_ready)`. A pending word is committed only on a clock edge for which no tile is presenting a stalled injection.
5. **Commit:** `cfg_reg <= cfg_next` and `cfg_pend <= 0`. The tile link-enable signals are decoded from `cfg_reg`, so the new active configuration takes effect after the register update.

## Important RTL priority detail

The sequential block is an `if / else if`:
- `cfg_we && cfg_ok` has priority and stages (or replaces) the pending value.
- Otherwise, if an update is pending and `!any_stalled`, the pending value commits.

Consequently, a new legal write while another value is pending replaces `cfg_next`; it does not queue a second transaction. An illegal write asserts `cfg_reject`; because it does not satisfy the first branch, an already-pending legal value can still commit in that cycle if the network has no stalled tile injection.

## 24-bit configuration map

Each domain owns six bits in `cfg_in[d*6 +: 6]`:

| Bit within domain | Link | Endpoint pair |
|---:|---|---|
| 0 | Horizontal | loc0 ↔ loc1 |
| 1 | Horizontal | loc2 ↔ loc3 |
| 2 | Vertical | loc0 ↔ loc2 |
| 3 | Vertical | loc1 ↔ loc3 |
| 4 | Main diagonal | loc0 ↔ loc3 |
| 5 | Anti-diagonal | loc1 ↔ loc2 |

The two diagonal alternatives are mutually exclusive per domain. The RTL validator rejects a configuration if both diagonal bits are set in any domain.

## Scope and interpretation

The guard protects a tile's currently presented injection packet from changing egress channel while it is stalled. It is not a global network-quiescence test: it does not wait for all in-flight packets to drain, and it does not test `noc_empty` before committing. Do not describe this mechanism as a full network drain or a globally quiescent reconfiguration protocol.

## Source

- `rtl/top/muqarnas_noc16.sv` — validation, pending register, commit condition, active configuration decode.
- `rtl/router/mq_tile.sv` — per-tile use of the active link enables and selected-channel handshake.
