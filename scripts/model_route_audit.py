#!/usr/bin/env python3
"""
MODEL-ONLY audit of rtl/original/muqarnas_route_unit.sv.
This is a line-by-line Python PORT of the SystemVerilog, NOT an execution of the RTL.
Findings are about the logic as transcribed; they must be re-confirmed with a real
simulator (iverilog/verilator) -- see tb/ and Makefile.
"""
import itertools, json, sys

def make(N):
    if N == 16:  P = dict(N=16, ND=4, NR=0, IDW=5, NM=4, SIDE=4, DS=2)
    else:        P = dict(N=256, ND=16, NR=4, IDW=9, NM=64, SIDE=16, DS=4)
    P['DPS'] = P['SIDE']//P['DS']; P['MPD'] = (P['DS']//2)*(P['DS']//2)
    P['ROOT'] = P['N']+P['ND']+P['NR']
    return P

def domain_of(P, pe):
    rr, cc = pe//P['SIDE'], pe % P['SIDE']
    return (rr//P['DS'])*P['DPS'] + (cc//P['DS'])
def region_of_domain(P, d):
    rr, cc = d//P['DPS'], d % P['DPS']
    return (rr//2)*2 + (cc//2)

FIXED = False
def route(P, mesh, axial, diag, choice, cur, dst):
    """returns (valid, deliver, err, nxt). Mirrors always_comb of the SV."""
    N, SIDE, DS = P['N'], P['SIDE'], P['DS']
    valid = deliver = err = 0; nxt = 0
    if dst < 0 or dst >= N or cur < 0 or cur > P['ROOT']:
        return (0,0,1,0)
    dd = domain_of(P, dst); dr = region_of_domain(P, dd)
    if mesh:
        if cur >= N: return (0,0,1,0)
        if cur == dst: return (0,1,0,0)
        cr, cc, tr, tc = cur//SIDE, cur % SIDE, dst//SIDE, dst % SIDE
        if cc < tc: nxt = cur+1
        elif cc > tc: nxt = cur-1
        elif cr < tr: nxt = cur+SIDE
        else: nxt = cur-SIDE
        return (1,0,0,nxt)
    if cur < N:
        if cur == dst: return (0,1,0,0)
        cd = domain_of(P, cur); direct = 0
        if cd == dd:
            cr, cc, tr, tc = cur//SIDE, cur % SIDE, dst//SIDE, dst % SIDE
            rd, cdl = abs(cr-tr), abs(cc-tc)
            if axial and rd+cdl == 1: direct = 1
            if diag and rd == 1 and cdl == 1:
                lr, lc = min(cr,tr), min(cc,tc)
                if FIXED and not (lr % 2 == 0 and lc % 2 == 0):
                    return (1,0,0,N + domain_of(P, cur))
                dom_r, dom_c = lr//DS, lc//DS
                cd2 = dom_r*P['DPS'] + dom_c
                lmr, lmc = (lr-dom_r*DS)//2, (lc-dom_c*DS)//2
                mi = cd2*P['MPD'] + lmr*(DS//2) + lmc
                main = ((cr<tr and cc<tc) or (cr>tr and cc>tc))
                if mi < P['NM']:
                    bit = (choice >> mi) & 1
                    if (bit == 0 and main) or (bit == 1 and not main): direct = 1
        nxt = dst if direct else N + domain_of(P, cur)
        return (1,0,0,nxt)
    if cur < N+P['ND']:
        cd = cur-N
        if cd == dd: nxt = dst
        elif N == 16: nxt = P['ROOT']
        else: nxt = N+P['ND']+region_of_domain(P, cd)
        return (1,0,0,nxt)
    if cur < N+P['ND']+P['NR']:
        cr_ = cur-(N+P['ND'])
        nxt = N+dd if cr_ == dr else P['ROOT']
        return (1,0,0,nxt)
    if cur == P['ROOT']:
        nxt = N+dd if N == 16 else N+P['ND']+dr
        return (1,0,0,nxt)
    return (0,0,1,0)

def legal_pe_edge(P, a, b, axial, diag, choice):
    """Topologically legitimate direct PE->PE link under the *paper/README* definition:
       axial = Manhattan-1 inside a domain; diagonal = pair inside ONE aligned 2x2 motif."""
    SIDE, DS = P['SIDE'], P['DS']
    if domain_of(P,a) != domain_of(P,b): return False
    ar,ac,br,bc = a//SIDE,a%SIDE,b//SIDE,b%SIDE
    rd, cd = abs(ar-br), abs(ac-bc)
    if rd+cd == 1: return bool(axial)
    if rd == 1 and cd == 1:
        lr, lc = min(ar,br), min(ac,bc)
        aligned = (lr % 2 == 0) and (lc % 2 == 0)      # inside a single 2x2 motif
        return aligned and bool(diag)
    return False

def walk(P, axial, diag, choice, src, dst, maxhop=12):
    cur, hops, path = src, 0, [src]
    while hops < maxhop:
        v,dl,e,n = route(P,0,axial,diag,choice,cur,dst)
        if e: return ('ERR',path)
        if dl: return ('OK',path)
        if not v: return ('NOVALID',path)
        path.append(n); cur = n; hops += 1
    return ('LOOP',path)

def run():
    results = {}
    for N in (16,256):
        P = make(N)
        stats = dict(walks=0, ok=0, bad=[], illegal_direct=[], max_hops=0, route_err_expected=0)
        choices = range(16) if N == 16 else [0, (1<<64)-1, 0x5555555555555555, 0xAAAAAAAAAAAAAAAA]
        pes = range(N)
        for axial, diag in itertools.product((0,1),(0,1)):
            for choice in choices:
                if N == 256 and (axial,diag) == (0,0) and choice != 0: continue
                srcs = pes if N == 16 else range(0,N,1)
                for s in srcs:
                    dsts = pes if N == 16 else list(range(0,N,7))+[255,0,17,34]
                    for d in dsts:
                        st, path = walk(P, axial, diag, choice, s, d)
                        stats['walks'] += 1
                        if st == 'OK':
                            stats['ok'] += 1
                            stats['max_hops'] = max(stats['max_hops'], len(path)-1)
                            for a,b in zip(path, path[1:]):
                                if a < N and b < N and not legal_pe_edge(P,a,b,axial,diag,choice):
                                    if len(stats['illegal_direct']) < 6:
                                        stats['illegal_direct'].append(dict(N=N,src_node=a,next=b,axial=axial,diag=diag))
                                    stats.setdefault('illegal_direct_count',0)
                                    stats['illegal_direct_count'] += 1
                        else:
                            if s == d: continue
                            stats['bad'].append((s,d,st))
        stats['bad'] = stats['bad'][:5]
        results[N] = stats
    # out-of-range handling
    P16 = make(16)
    oor = {
     'dst=16 (non-PE) -> err': route(P16,0,1,1,0,3,16)[2] == 1,
     'cur=21 (>ROOT) -> err': route(P16,0,1,1,0,21,3)[2] == 1,
     'mesh_mode with cur>=N -> err': route(P16,1,0,0,0,16,3)[2] == 1,
    }
    return dict(results=results, out_of_range=oor)

if __name__ == '__main__':
    for fixed in (False, True):
        FIXED = fixed
        r = run()
        print('=== variant:', 'FIXED (rtl/routing)' if fixed else 'ORIGINAL (rtl/original)')
        for N, st in r['results'].items():
            print(f"  N={N}: walks={st['walks']} delivered={st['ok']} undelivered={len(st['bad'])} "
                  f"max_hops={st['max_hops']} illegal_direct_edges={st.get('illegal_direct_count',0)}")
            if st['illegal_direct']: print('    examples:', st['illegal_direct'][:3])
        print('  out_of_range:', r['out_of_range'])
