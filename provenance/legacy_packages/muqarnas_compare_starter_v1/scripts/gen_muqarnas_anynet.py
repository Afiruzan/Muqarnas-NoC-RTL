#!/usr/bin/env python3
"""Generate a BookSim2 AnyNet graph for the current 4x4 Muqarnas RTL topology.

The PE/domain mapping and link-bit meaning are validated against the RTL files.
The generated graph contains 21 routers (16 terminal PE routers, 4 domain
switches, 1 root) and 16 terminal nodes. The companion BookSim routing patch
is required: stock min_anynet permits transit through a PE tile, unlike mq_tile.sv.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def dom(pe: int) -> int:
    return (((pe >> 2) >> 1) << 1) + ((pe & 3) >> 1)


def loc(pe: int) -> int:
    return (((pe >> 2) & 1) << 1) + (pe & 1)


def pe_of(d: int, l: int) -> int:
    return ((((d >> 1) << 1) + (l >> 1)) * 4) + ((d & 1) << 1) + (l & 1)


def validate_rtl(rtl_root: Path) -> None:
    funcs = (rtl_root / "rtl/common/mq_funcs.svh").read_text(encoding="utf-8")
    top = (rtl_root / "rtl/top/muqarnas_noc16.sv").read_text(encoding="utf-8")
    tile = (rtl_root / "rtl/router/mq_tile.sv").read_text(encoding="utf-8")
    required = [
        "mq_dom = (((pe >> 2) >> 1) << 1) + ((pe & 3) >> 1);",
        "mq_loc = (((pe >> 2) & 1) << 1) + (pe & 1);",
        "mq_pe = ((((d >> 1) << 1) + (l >> 1)) * 4) + ((d & 1) << 1) + (l & 1);",
    ]
    for token in required:
        if token not in funcs:
            raise SystemExit(f"RTL mapping precondition failed: missing `{token}`")
    if "cfg bit order per domain d (cfg[d*6 +: 6])" not in top:
        raise SystemExit("RTL config-bit ordering comment not found; inspect RTL before generating graph")
    tile_l = tile.lower()
    if "it never" not in tile_l or "terminal-only" not in tile_l:
        raise SystemExit("Expected terminal-only PE tile documentation not found; inspect mq_tile.sv")


def build_graph(cfg: int):
    if cfg < 0 or cfg >= (1 << 24):
        raise ValueError("cfg must be a 24-bit unsigned integer")
    for d in range(4):
        group = (cfg >> (6 * d)) & 0x3F
        if (group & 0x30) == 0x30:
            raise ValueError(f"Illegal configuration: both diagonals enabled in domain {d}")

    pe_map = {d: [pe_of(d, l) for l in range(4)] for d in range(4)}
    flattened = sorted(p for row in pe_map.values() for p in row)
    if flattened != list(range(16)):
        raise RuntimeError(f"PE/domain mapping is not a bijection: {pe_map}")
    if pe_map != {0: [0, 1, 4, 5], 1: [2, 3, 6, 7], 2: [8, 9, 12, 13], 3: [10, 11, 14, 15]}:
        raise RuntimeError(f"Unexpected mapping vs checked RTL mapping: {pe_map}")

    root = 20
    edges = set()
    for p in range(16):
        edges.add(tuple(sorted((p, 16 + dom(p)))))
    for d in range(4):
        edges.add(tuple(sorted((16 + d, root))))

    # Per-domain cfg bit order from muqarnas_noc16.sv:
    # 0 H(0-1), 1 H(2-3), 2 V(0-2), 3 V(1-3), 4 main diagonal (0-3), 5 anti (1-2).
    local_pairs = [(0, 1), (2, 3), (0, 2), (1, 3), (0, 3), (1, 2)]
    for d in range(4):
        group = (cfg >> (6 * d)) & 0x3F
        for bit, (a, b) in enumerate(local_pairs):
            if (group >> bit) & 1:
                edges.add(tuple(sorted((pe_of(d, a), pe_of(d, b)))))

    adj = {r: [] for r in range(21)}
    for a, b in sorted(edges):
        adj[a].append(b)
    lines = []
    for r in range(21):
        toks = ["router", str(r)]
        if r < 16:
            toks += ["node", str(r)]
        for n in sorted(adj[r]):
            toks += ["router", str(n)]
        lines.append(" ".join(toks))

    lateral = len(edges) - 20
    meta = {
        "model": "Muqarnas-NoC current 4x4 RTL graph",
        "config_hex": f"0x{cfg:06x}",
        "routers": 21,
        "terminals": 16,
        "router_ids": {"PE_tiles": "0..15", "domain_switches": "16..19", "root_switch": 20},
        "pe_to_domain": {str(d): pe_map[d] for d in range(4)},
        "backbone_undirected_links": 20,
        "enabled_lateral_undirected_links": lateral,
        "total_undirected_router_links": len(edges),
        "tile_policy": "terminal-only; direct lateral transfer only if source and destination are directly connected; otherwise use hierarchy",
        "mapping_functions": {
            "mq_dom": "(((pe >> 2) >> 1) << 1) + ((pe & 3) >> 1)",
            "mq_loc": "(((pe >> 2) & 1) << 1) + (pe & 1)",
            "mq_pe": "((((d >> 1) << 1) + (l >> 1)) * 4) + ((d & 1) << 1) + (l & 1)",
        },
        "important_scope": "This graph is a functional topology abstraction. It does not by itself reproduce RTL buffers, arbitration timing, fixed disabled ports, 40-bit flit datapath, or full physical area/power.",
    }
    return "\n".join(lines) + "\n", meta


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl-root", type=Path, required=True, help="Muqarnas-NoC-RTL-Final project root")
    ap.add_argument("--output-dir", type=Path, required=True)
    ap.add_argument("--cfg", type=lambda x: int(x, 0), default=0x7DF7DF,
                    help="24-bit cfg mask (default 0x7df7df, matching RTL open-loop express test)")
    args = ap.parse_args()
    validate_rtl(args.rtl_root)
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name, cfg in [("tree", 0), ("express", args.cfg)]:
        graph, meta = build_graph(cfg)
        (args.output_dir / f"muqarnas_{name}.anynet").write_text(graph, encoding="utf-8")
        (args.output_dir / f"muqarnas_{name}.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(f"Generated Tree-only and Express graphs in: {args.output_dir}")
    print("Mapping:", {d: [pe_of(d, l) for l in range(4)] for d in range(4)})
    print("Tree: 21 routers, 16 terminals, 20 backbone links, 0 lateral links")
    print(f"Express: 21 routers, 16 terminals, 20 backbone links, {build_graph(args.cfg)[1]['enabled_lateral_undirected_links']} lateral links")

if __name__ == "__main__":
    main()
