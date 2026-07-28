#!/home/s8/Babel/.venv/bin/python
"""Authoritative per-scope/per-kind parse from Verilator coverage.dat directly.
This is the exact input verilator_coverage reads, so totals must match --report summary."""
from __future__ import annotations
import json, re, sys, hashlib
from collections import defaultdict
from pathlib import Path

DATS = [Path(p) for p in sys.argv[1:]]

def scope_of(sf: str) -> str:
    if '/RTL-C-0030/src/' in sf:
        seg = sf.split('/RTL-C-0030/src/')[1]
        if seg.startswith('rtl/gpgpu/'): return 'frozen-gpgpu-core'
        if seg.startswith('rtl/dram/'):  return 'dram-storage'
        if seg.startswith('cbb/'):       return 'cbb'
        if seg.startswith('rtl/'):       return 'dut-eligible'
        return 'other-rtl'
    if 'verilated' in sf or '.local/eda' in sf: return 'verilator-runtime'
    if '/work/WP-' in sf and '/src/' in sf:      return 'tb'
    return 'other'

FS = '\x01'; VS = '\x02'
RE_C = re.compile(r"^C '(" + re.escape(FS) + r".*?)\s+(\d+)\s*$")

# bin key per kind — must dedupe across merged DBs (Verilator same bin repeats per test)
# kind -> { sf -> {binkey -> hits } }
data = defaultdict(lambda: defaultdict(lambda: defaultdict(int)))
db_digests = {}
for dat in DATS:
    h = hashlib.sha256()
    with open(dat,'rb') as fh:
        b = fh.read()
    h.update(b)
    db_digests[str(dat)] = h.hexdigest()
    for raw in open(dat):
        if not raw.startswith("C '"): continue
        m = RE_C.match(raw)
        if not m: continue
        blob, cnt = m.group(1), int(m.group(2))
        parts = blob.split(FS)
        d = {}
        for p in parts:
            if not p: continue
            if VS in p:
                k,v = p.split(VS,1); d[k]=v
        sf = d.get('f'); kind = d.get('t')
        if not sf or not kind: continue
        key = (d.get('l'), d.get('n'), d.get('page'), d.get('o'), d.get('h'))
        data[kind][sf][key] += cnt

KINDS = ['line','branch','toggle','expr','fsm_state','fsm_arc','covergroup']
def agg(kind):
    by_scope = defaultdict(lambda:[0,0])
    for sf, bins in data.get(kind, {}).items():
        sc = scope_of(sf)
        for k, hits in bins.items():
            by_scope[sc][1]+=1
            if hits>0: by_scope[sc][0]+=1
    return by_scope

# also aggregate fsm = fsm_state+fsm_arc if both present
def agg_combined(kinds):
    by_scope = defaultdict(lambda:[0,0])
    for k in kinds:
        for sc,(c,t) in agg(k).items():
            by_scope[sc][0]+=c; by_scope[sc][1]+=t
    return by_scope

print('PER-SCOPE / PER-KIND (authoritative from .dat, must match verilator_coverage --report)')
print('TIER_P denominator = dut-eligible ONLY')
print()
all_scopes = set()
per_kind={}
for kind in KINDS:
    d = agg(kind)
    per_kind[kind]=d
    all_scopes.update(d.keys())
# fsm combined
fsm = agg_combined(['fsm_state','fsm_arc'])
per_kind['fsm']=fsm
all_scopes.update(fsm.keys())

print(f'{"scope":22s} ' + ' '.join(f'{k:>18s}' for k in ['line','branch','toggle','expr','fsm','covergroup']))
for sc in sorted(all_scopes):
    row=[sc]
    for k in ['line','branch','toggle','expr','fsm','covergroup']:
        c,t = per_kind[k].get(sc,[0,0])
        pct = f'{c/t*100:.1f}%' if t else '-'
        row.append(f'{c}/{t}={pct}')
    print(f'{sc:22s} ' + ' '.join(f'{c:>18s}' for c in row[1:]))

print()
print('== whole-DB totals (cross-check vs verilator_coverage) ==')
whole={}
for k in ['line','branch','toggle','expr','fsm_state','fsm_arc','covergroup','fsm']:
    tc=sum(v[0] for v in per_kind[k].values()); tt=sum(v[1] for v in per_kind[k].values())
    whole[k]=f'{tc}/{tt}'
    pct = f'{tc/tt*100:.1f}%' if tt else '0.0%'
    print(f'  {k:12s} {tc:7d}/{tt:7d} = {pct}')

out={
 "per_scope_per_kind": {k:{sc:list(v) for sc,v in per_kind[k].items()} for k in per_kind},
 "whole_db": whole,
 "db_digests": db_digests,
 "scope_legend": {
   "dut-eligible":"rtl/{ctrl,io,dft,mgmt,top} — TIER_P denominator",
   "frozen-gpgpu-core":"rtl/gpgpu/** — excluded by profile EXC-FROZEN-GPGPU-CORE",
   "dram-storage":"rtl/dram/** — excluded (DRAM storage)",
   "cbb":"cbb/** — excluded (CBB)",
   "verilator-runtime":"verilator include — excluded (tool)",
   "tb":"work/WP-*/src TB files — excluded (not RTL)",
 },
 "tier_p_eligible_scope":"dut-eligible",
}
Path('/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/coverage/work/per_scope_authoritative.json').write_text(json.dumps(out,indent=2))
print('\nWrote per_scope_authoritative.json')
