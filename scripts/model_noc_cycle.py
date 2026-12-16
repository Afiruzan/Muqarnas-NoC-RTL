#!/usr/bin/env python3
"""
CYCLE-LEVEL PYTHON MODEL of the micro-architecture in rtl/ (16-PE Muqarnas-NoC).
*** This is a MODEL written by the same author as the RTL. It is NOT a simulation of the RTL and its
    numbers must never be reported as RTL measurements. Purpose: (1) sanity-check the design decisions
    (no deadlock/loss, expected latencies) and (2) provide golden expectations that the RTL testbench
    asserts (e.g. 4/2/1-cycle latencies). Compare against the real RTL results once a simulator is available. ***
Semantics mirrored: input FIFO per port (depth 4), per-output round-robin arbiter with grant lock,
valid/ready (push only if FIFO not full in the PRE-edge state), terminal-only tiles, single-hop express.
"""
import collections, random, csv, os, sys
DEPTH = 4
def dom(pe): return ((pe>>2)>>1)*2 + ((pe&3)>>1)
def loc(pe): return (((pe>>2)&1)<<1) + (pe&1)
def pe_of(d,l): return (((d>>1)<<1)+(l>>1))*4 + ((d&1)<<1) + (l&1)

class RR:
    def __init__(s,n): s.n=n; s.ptr=0; s.lock=None
    def grant(s,req):
        if s.lock is not None and req[s.lock]: return s.lock
        for i in range(s.n):
            k=(s.ptr+i)%s.n
            if req[k]: return k
        return None
    def update(s,g,adv):
        if g is None: s.lock=None
        elif adv: s.ptr=(g+1)%s.n; s.lock=None
        else: s.lock=g

class NoC:
    def __init__(s, cfg=None):
        # fifos: tile (pe,port 0=up,1=H,2=V,3=D); dsw (d,port 0..4); root (port d)
        s.tf={(p,k):collections.deque() for p in range(16) for k in range(4)}
        s.sf={(d,k):collections.deque() for d in range(4) for k in range(5)}
        s.rf={k:collections.deque() for k in range(4)}
        s.t_arb={p:RR(4) for p in range(16)}
        s.s_arb={(d,o):RR(5) for d in range(4) for o in range(5)}
        s.r_arb={o:RR(4) for o in range(4)}
        s.cfg=cfg or [0]*4     # per-domain 6-bit
        s.cyc=0
    def link_en(s,p,k):  # k: 0=H 1=V 2=D
        d,l=dom(p),loc(p); c=s.cfg[d]
        if k==0: return (c>>(l>>1))&1
        if k==1: return (c>>(2+(l&1)))&1
        return (c>>(4+(1 if l in (1,2) else 0)))&1
    def full(s,dq): return len(dq)>=DEPTH
    def step(s, tx, rx_ready):
        """tx[pe]=flit or None (offered). flit=(src,dst,pid). returns (accepted list, delivered list)."""
        pops=[]; pushes=[]; acc=[]; dlv=[]
        # tile injection
        for p in range(16):
            f=tx[p]
            if f is None: continue
            src,dst,pid=f
            if dst==p or src!=p: acc.append((p,f,'bad')); continue
            tgt=('tup',p)
            if dom(dst)==dom(p):
                diff=loc(dst)^loc(p)
                if diff in (1,2,3) and s.link_en(p,diff-1):
                    q=pe_of(dom(p),loc(p)^diff); tgt=('tf',(q,diff))     # partner's lateral input k=diff
            if tgt[0]=='tup': q=s.sf[(dom(p),loc(p))]; key=('sf',(dom(p),loc(p)))
            else: q=s.tf[tgt[1]]; key=tgt
            if not s.full(q): pushes.append((key,f)); acc.append((p,f,'ok'))
        # domain switches
        for d in range(4):
            heads={i:(s.sf[(d,i)][0] if s.sf[(d,i)] else None) for i in range(5)}
            want={i:(None if heads[i] is None else (loc(heads[i][1]) if dom(heads[i][1])==d else 4)) for i in range(5)}
            for o in range(5):
                req=[want[i]==o for i in range(5)]
                g=s.s_arb[(d,o)].grant(req)
                if o<4: q=s.tf[(pe_of(d,o),0)]; key=('tf',(pe_of(d,o),0))
                else:   q=s.rf[d]; key=('rf',d)
                adv = g is not None and not s.full(q)
                if adv: pops.append(('sf',(d,g))); pushes.append((key,heads[g]))
                s.s_arb[(d,o)].update(g,adv)
        # root
        heads={i:(s.rf[i][0] if s.rf[i] else None) for i in range(4)}
        for o in range(4):
            req=[heads[i] is not None and dom(heads[i][1])==o for i in range(4)]
            g=s.r_arb[o].grant(req); q=s.sf[(o,4)]
            adv = g is not None and not s.full(q)
            if adv: pops.append(('rf',g)); pushes.append((('sf',(o,4)),heads[g]))
            s.r_arb[o].update(g,adv)
        # tile ejection
        for p in range(16):
            req=[bool(s.tf[(p,k)]) for k in range(4)]
            g=s.t_arb[p].grant(req); adv = g is not None and rx_ready[p]
            if adv: pops.append(('tf',(p,g))); dlv.append((p,s.tf[(p,g)][0]))
            s.t_arb[p].update(g,adv)
        # apply
        for kind,key in pops:
            {'sf':s.sf,'tf':s.tf,'rf':s.rf}[kind][key].popleft()
        for (kind,key),f in pushes:
            {'sf':s.sf,'tf':s.tf,'rf':s.rf}[kind][key].append(f)
        s.cyc+=1
        return acc,dlv
    def occupancy(s): return sum(len(v) for d in (s.tf,s.sf,s.rf) for v in d.values())

def one_packet(src,dst,cfg):
    n=NoC(cfg); pend=(src,dst,1); acc_c=None
    for _ in range(50):
        tx=[None]*16
        if pend: tx[src]=pend
        acc,dlv=n.step(tx,[True]*16)
        if acc and acc_c is None: acc_c=n.cyc; pend=None
        if dlv: return n.cyc-acc_c
    return None

def run(pattern,rate,cfg,seed,warm=200,meas=1000,drain=20000):
    rnd=random.Random(seed); n=NoC(cfg); pend=[None]*16; pid=1
    lat={}; acc_c={}; created=0; deliv=0; acc_w=0; del_w=0; maxocc=0; stall=0
    def pick(i):
        if pattern=='uniform': d=rnd.randrange(15); return d+1 if d>=i else d
        if pattern=='hotspot':
            if rnd.random()<0.5 and i!=5: return 5
            d=rnd.randrange(15); return d+1 if d>=i else d
        if pattern=='transpose':
            d=(i%4)*4+(i//4); return 15-i if d==i else d
        if pattern=='nearest':
            r,c=divmod(i,4); nb=[]
            if r>0: nb.append(i-4)
            if r<3: nb.append(i+4)
            if c>0: nb.append(i-1)
            if c<3: nb.append(i+1)
            return rnd.choice(nb)
    total=warm+meas
    for t in range(total+drain):
        gen = t<total
        for i in range(16):
            if pend[i] is None and gen and rnd.random()<rate:
                pend[i]=(i,pick(i),pid); pid+=1; created+=1
        acc,dlv=n.step(list(pend),[True]*16)
        measuring = warm<=t<total
        for p,f,k in acc:
            acc_c[f[2]]=n.cyc; pend[p]=None
            if measuring: acc_w+=1
        for p,f in dlv:
            assert f[1]==p, "misdelivery in model"
            deliv+=1; lat[f[2]]=(n.cyc-acc_c[f[2]], warm<=acc_c[f[2]]-0<total)
            if measuring: del_w+=1
        maxocc=max(maxocc,n.occupancy())
        if not gen and all(x is None for x in pend) and n.occupancy()==0: break
    ok = (deliv==created)
    ml=[v[0] for v in lat.values() if v[1]]
    return dict(created=created,delivered=deliv,lossless=ok,mean_lat=(sum(ml)/len(ml) if ml else 0),
                thr_acc=acc_w/(meas*16),thr_del=del_w/(meas*16),max_occ=maxocc)

if __name__=='__main__':
    out=['MODEL-ONLY RESULTS (python cycle model of the RTL micro-architecture; NOT RTL measurements)']
    CF_ALL=[0x1F]*4
    out.append('--- single-packet latency in cycles (TX accept -> RX handshake) ---')
    for name,s,d,cfg in [('inter-domain PE0->PE15 (tree)',0,15,[0]*4),('adjacent PE0->PE1 tree-only',0,1,[0]*4),
                         ('adjacent PE0->PE1 express',0,1,[0x0F]*4),('diagonal PE0->PE5 tree',0,5,[0]*4),
                         ('diagonal PE0->PE5 main-diag on',0,5,[0x10]*4),('diagonal PE0->PE5 anti-diag on (tree fallback)',0,5,[0x20]*4)]:
        out.append(f'  {name}: {one_packet(s,d,cfg)}')
    out.append('--- random traffic: lossless? (open loop, 1 pending flit per PE, drained at end) ---')
    rows=[]
    for pat in ('uniform','hotspot','transpose','nearest'):
        for rate in (0.05,0.2,0.4):
            for cm,cfg in (('tree_only',[0]*4),('axial+main_diag',CF_ALL)):
                for seed in (1,2):
                    r=run(pat,rate,cfg,seed); r.update(pattern=pat,rate=rate,cfg=cm,seed=seed); rows.append(r)
                    assert r['lossless'], f'MODEL LOSS/DEADLOCK {pat} {rate} {cm} {seed}'
    out.append(f'  {len(rows)} model runs, all lossless, no deadlock within drain bound')
    for pat in ('uniform','transpose','nearest'):
        for cm in ('tree_only','axial+main_diag'):
            sel=[r for r in rows if r['pattern']==pat and r['cfg']==cm and r['rate']==0.4]
            out.append(f'  {pat:9s} {cm:16s} rate0.4: delivered thr={sum(r["thr_del"] for r in sel)/len(sel):.3f} flits/cyc/PE, mean lat={sum(r["mean_lat"] for r in sel)/len(sel):.2f}')
    os.makedirs('results/model',exist_ok=True)
    with open('results/model/MODEL_ONLY_cycle_model_runs.csv','w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)
    print('\n'.join(out))
