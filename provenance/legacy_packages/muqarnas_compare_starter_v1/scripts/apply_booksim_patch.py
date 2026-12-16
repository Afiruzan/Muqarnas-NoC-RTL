#!/usr/bin/env python3
"""Safely patch BookSim2 AnyNet with Muqarnas terminal-only routing and exit codes."""
from __future__ import annotations
import argparse
import datetime
import shutil
from pathlib import Path

GLOBAL_BLOCK = '''map<int, int>* global_routing_table;
// Source-aware route map matching the Muqarnas terminal-only PE tiles.
// [source PE][destination PE][current router] = output port.
static vector<map<int, map<int, int> > > global_muqarnas_route_table;
static int mq_dom_cpp(int pe) {
  return (((pe >> 2) >> 1) << 1) + ((pe & 3) >> 1);
}'''
BUILD_BLOCK = '''  global_routing_table = &routing_table[0];

  // Match mq_tile.sv: PE tiles are terminal-only. A lateral connection is
  // used only as a direct source-to-destination bypass, never as transit.
  global_muqarnas_route_table.clear();
  global_muqarnas_route_table.resize(16);
  const int root_router = 20;
  for (int src = 0; src < 16; ++src) {
    const int src_dom_router = 16 + mq_dom_cpp(src);
    for (int dst = 0; dst < 16; ++dst) {
      map<int, int> per_router;
      if (src == dst) {
        map<int, pair<int,int> >::iterator self_eject = router_list[0][dst].find(dst);
        assert(self_eject != router_list[0][dst].end());
        per_router[dst] = self_eject->second.first;
        global_muqarnas_route_table[src][dst] = per_router;
        continue;
      }
      map<int, pair<int,int> >::iterator direct_it = router_list[1][src].find(dst);
      if ((mq_dom_cpp(src) == mq_dom_cpp(dst)) && (direct_it != router_list[1][src].end())) {
        per_router[src] = direct_it->second.first;
      } else {
        map<int, pair<int,int> >::iterator up_it = router_list[1][src].find(src_dom_router);
        assert(up_it != router_list[1][src].end());
        per_router[src] = up_it->second.first;
      }
      map<int, pair<int,int> >::iterator eject_it = router_list[0][dst].find(dst);
      assert(eject_it != router_list[0][dst].end());
      per_router[dst] = eject_it->second.first;
      const int src_dom = mq_dom_cpp(src);
      const int dst_dom_router = 16 + mq_dom_cpp(dst);
      if (src_dom == mq_dom_cpp(dst)) {
        map<int, pair<int,int> >::iterator local_it = router_list[1][src_dom_router].find(dst);
        assert(local_it != router_list[1][src_dom_router].end());
        per_router[src_dom_router] = local_it->second.first;
      } else {
        map<int, pair<int,int> >::iterator root_it = router_list[1][src_dom_router].find(root_router);
        assert(root_it != router_list[1][src_dom_router].end());
        per_router[src_dom_router] = root_it->second.first;
        map<int, pair<int,int> >::iterator down_it = router_list[1][root_router].find(dst_dom_router);
        assert(down_it != router_list[1][root_router].end());
        per_router[root_router] = down_it->second.first;
        map<int, pair<int,int> >::iterator dest_local_it = router_list[1][dst_dom_router].find(dst);
        assert(dest_local_it != router_list[1][dst_dom_router].end());
        per_router[dst_dom_router] = dest_local_it->second.first;
      }
      global_muqarnas_route_table[src][dst] = per_router;
    }
  }
'''
ROUTE_FUNC = '''

// Muqarnas-specific routing for the current 4x4 / 16-PE terminal-only RTL topology.
void muqarnas_anynet( const Router *r, const Flit *f, int in_channel,
                      OutputSet *outputs, bool inject ) {
  (void)in_channel;
  int vcBegin = 0, vcEnd = gNumVCs - 1;
  if (f->type == Flit::READ_REQUEST) { vcBegin = gReadReqBeginVC; vcEnd = gReadReqEndVC; }
  else if (f->type == Flit::WRITE_REQUEST) { vcBegin = gWriteReqBeginVC; vcEnd = gWriteReqEndVC; }
  else if (f->type == Flit::READ_REPLY) { vcBegin = gReadReplyBeginVC; vcEnd = gReadReplyEndVC; }
  else if (f->type == Flit::WRITE_REPLY) { vcBegin = gWriteReplyBeginVC; vcEnd = gWriteReplyEndVC; }
  outputs->Clear();
  if (inject) {
    // BookSim requests a VC range before a Router object exists.
    outputs->AddRange(-1, vcBegin, vcEnd);
    return;
  }
  assert(r != NULL);
  assert(f->src >= 0 && f->src < 16);
  assert(f->dest >= 0 && f->dest < 16);
  const int rid = r->GetID();
  map<int, map<int, int> >::iterator dst_it = global_muqarnas_route_table[f->src].find(f->dest);
  assert(dst_it != global_muqarnas_route_table[f->src].end());
  map<int, int>::iterator route_it = dst_it->second.find(rid);
  assert(route_it != dst_it->second.end());
  outputs->AddRange(route_it->second, vcBegin, vcEnd);
}
'''


def replace_once(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"Precondition failed for {label}: expected exactly one anchor, found {count}")
    return text.replace(old, new, 1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--booksim-src", type=Path, required=True, help="BookSim2 src directory")
    args = ap.parse_args()
    src = args.booksim_src.resolve()
    cpp = src / "networks/anynet.cpp"
    hpp = src / "networks/anynet.hpp"
    main_cpp = src / "main.cpp"
    for path in [cpp, hpp, main_cpp]:
        if not path.is_file():
            raise SystemExit(f"Missing expected BookSim2 source file: {path}")
    s_cpp = cpp.read_text(encoding="utf-8")
    s_hpp = hpp.read_text(encoding="utf-8")
    s_main = main_cpp.read_text(encoding="utf-8")
    if "muqarnas_anynet" in s_cpp or "muqarnas_anynet" in s_hpp:
        raise SystemExit("Muqarnas BookSim patch already appears to be installed; no files changed")
    if "return result ? -1 : 0;" not in s_main:
        raise SystemExit("Expected stock BookSim main.cpp return-code line not found; no files changed")
    stamp = datetime.datetime.now().strftime("%Y%m%dT%H%M%S")
    backups = []
    for path in [cpp, hpp, main_cpp]:
        backup = path.with_name(path.name + f".bak_muqarnas_{stamp}")
        shutil.copy2(path, backup)
        backups.append(backup)
    s_cpp = replace_once(s_cpp, "map<int, int>* global_routing_table;", GLOBAL_BLOCK, "AnyNet global table")
    s_cpp = replace_once(s_cpp, '  gRoutingFunctionMap["min_anynet"] = &min_anynet;',
                         '  gRoutingFunctionMap["min_anynet"] = &min_anynet;\n  gRoutingFunctionMap["muqarnas_anynet"] = &muqarnas_anynet;',
                         "AnyNet routing registration")
    s_cpp = replace_once(s_cpp, "  global_routing_table = &routing_table[0];\n", BUILD_BLOCK, "AnyNet route table builder")
    s_cpp += ROUTE_FUNC
    decl = 'void muqarnas_anynet( const Router *r, const Flit *f, int in_channel, OutputSet *outputs, bool inject );\n'
    s_hpp = replace_once(s_hpp, "#endif", decl + "#endif", "AnyNet header declaration")
    s_main = replace_once(s_main, "return result ? -1 : 0;", "return result ? 0 : 1;", "BookSim process exit status")
    cpp.write_text(s_cpp, encoding="utf-8")
    hpp.write_text(s_hpp, encoding="utf-8")
    main_cpp.write_text(s_main, encoding="utf-8")
    print("PATCH_INSTALLED")
    print("Backups:")
    for b in backups:
        print(b)
    print("Next: cd <booksim-src> && make -j2")

if __name__ == "__main__":
    main()
