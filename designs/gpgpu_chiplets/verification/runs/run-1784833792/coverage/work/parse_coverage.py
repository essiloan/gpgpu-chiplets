#!/home/s8/Babel/.venv/bin/python
"""Parse Verilator coverage.dat + merged lcov .info to produce per-scope, per-kind
covered/total for TIER_P eligibility accounting. Read-only metric computation — this
feeds coverage_ledger.py raw rows. NEVER merges backends."""
from __future__ import annotations
import json, re, sys
from collections import defaultdict
from pathlib import Path

INFO = Path(sys.argv[1])
DATS = [Path(p) for p in sys.argv[2:]]

def scope_of(sf: str) -> str:
    s = sf
    if '/RTL-C-0030/src/' in s:
        seg = s.split('/RTL-C-0030/src/')[1]
        if seg.startswith('rtl/gpgpu/'):
            return 'frozen-gpgpu-core'
        if seg.startswith('rtl/dram/'):
            return 'dram-storage'
        if seg.startswith('cbb/'):
            return 'cbb'
        if seg.startswith('rtl/'):
            return 'dut-eligible'   # rtl/{ctrl,io,dft,mgmt,top}
        return 'other-rtl'
    if 'verilated' in s or '.local/eda' in s:
        return 'verilator-runtime'
    if '/work/WP-' in s and '/src/' in s:
        return 'tb'
    return 'other'

# ---- lcov .info: line + branch (authoritative) ----
# per-file line hits, branch hits
file_line = defaultdict(lambda: defaultdict(int))   # sf -> {line: hits}
file_br = defaultdict(lambda: defaultdict(int))     # sf -> {(line,br_id): hits}
cur = None
for ln in open(INFO):
    if ln.startswith('SF:'):
        cur = ln[3:].strip()
    elif ln.startswith('DA:'):
        body = ln[3:].strip()
        line, hits = body.split(',')
        file_line[cur][int(line)] += int(hits)
    elif ln.startswith('BRDA:'):
        body = ln[5:].strip()
        ln_num, br_id, taken, cnt = body.split(',')
        if cnt == '-' : cnt = 0
        file_br[cur][(int(ln_num), int(br_id))] += int(cnt)
    elif ln == 'end_of_record\n':
        cur = None

# ---- coverage.dat: toggle + fsm + expr + covergroup (lcov writer drops these) ----
# line format: C '\x01f\x02PATH\x01l\x02L\x01n\x02N\x01t\x02KIND\x01page\x02PAGE[\x01o\x02OPTS][\x01h\x02H] COUNT
file_toggle = defaultdict(lambda: defaultdict(int))  # sf -> {toggle_key: hits}
file_expr   = defaultdict(lambda: defaultdict(int))
file_fsm    = defaultdict(lambda: defaultdict(int))
file_cg     = defaultdict(lambda: defaultdict(int))
FS = '\x01'; VS = '\x02'
RE_C = re.compile(r"^C '(" + re.escape(FS) + r".*?)\s+(\d+)\s*$")

for dat in DATS:
    for raw in open(dat):
        if not raw.startswith("C '"): continue
        m = RE_C.match(raw)
        if not m: continue
        blob, cnt = m.group(1), int(m.group(2))
        # blob begins with FS; tokens are FS<key>VS<value>
        parts = blob.split(FS)
        d = {}
        for p in parts:
            if not p: continue
            if VS in p:
                k, v = p.split(VS, 1)
                d[k] = v
        sf = d.get('f'); kind = d.get('t')
        if not sf or not kind: continue
        key = (d.get('l'), d.get('n'), d.get('page'), d.get('o'))
        if kind == 'toggle':
            file_toggle[sf][key] += cnt
        elif kind == 'expr':
            file_expr[sf][key] += cnt
        elif kind in ('fsm_state','fsm_arc','fsm'):
            file_fsm[sf][key] += cnt
        elif kind in ('covergroup','cover','coverpoint'):
            file_cg[sf][key] += cnt

# Aggregate per scope. For each kind, "covered" = #bins with hits>0, "total" = #bins.
def agg(files_dict):
    by_scope = defaultdict(lambda: [0,0])  # scope -> [covered, total]
    for sf, bins in files_dict.items():
        sc = scope_of(sf)
        for k, hits in bins.items():
            by_scope[sc][1] += 1
            if hits > 0: by_scope[sc][0] += 1
    return by_scope

# line: from lcov DA — covered = lines with hits>0
line_by_scope = defaultdict(lambda:[0,0])
for sf, lines in file_line.items():
    sc = scope_of(sf)
    for ln, hits in lines.items():
        line_by_scope[sc][1]+=1
        if hits>0: line_by_scope[sc][0]+=1
br_by_scope = defaultdict(lambda:[0,0])
for sf, brs in file_br.items():
    sc = scope_of(sf)
    for b, hits in brs.items():
        br_by_scope[sc][1]+=1
        if hits>0: br_by_scope[sc][0]+=1
toggle_by_scope = agg(file_toggle)
expr_by_scope   = agg(file_expr)
fsm_by_scope    = agg(file_fsm)
cg_by_scope     = agg(file_cg)

def dump(name, d):
    print(f'== {name} (covered/total per scope) ==')
    for sc in sorted(d):
        c,t=d[sc]
        pct = (c/t*100) if t else None
        print(f'  {sc:22s} {c:7d}/{t:7d}  {pct if pct is not None else "-"}%')
    print()

print('SCOPE BREAKDOWN (per-kind, per-scope)')
print('Profile TIER_P denominator = dut-eligible ONLY (frozen-gpgpu-core/dram-storage/cbb/verilator-runtime/tb excluded)')
print()
dump('line', line_by_scope)
dump('branch', br_by_scope)
dump('toggle', toggle_by_scope)
dump('expr', expr_by_scope)
dump('fsm', fsm_by_scope)
dump('covergroup', cg_by_scope)

# Authoritative cross-check totals
print('== WHOLE-DB totals (for verilator_coverage summary cross-check) ==')
for name, d in [('line',line_by_scope),('branch',br_by_scope),('toggle',toggle_by_scope),
                ('expr',expr_by_scope),('fsm',fsm_by_scope),('covergroup',cg_by_scope)]:
    tc=sum(v[0] for v in d.values()); tt=sum(v[1] for v in d.values())
    print(f'  {name:11s} {tc}/{tt} = {(tc/tt*100 if tt else 0):.1f}%')

out = {
  "line_by_scope": {k:list(v) for k,v in line_by_scope.items()},
  "branch_by_scope": {k:list(v) for k,v in br_by_scope.items()},
  "toggle_by_scope": {k:list(v) for k,v in toggle_by_scope.items()},
  "expr_by_scope": {k:list(v) for k,v in expr_by_scope.items()},
  "fsm_by_scope": {k:list(v) for k,v in fsm_by_scope.items()},
  "covergroup_by_scope": {k:list(v) for k,v in cg_by_scope.items()},
  "scope_note": "dut-eligible = rtl/{ctrl,io,dft,mgmt,top}; excluded by profile = frozen-gpgpu-core, dram-storage, cbb, verilator-runtime, tb",
  "crosscheck_whole_db": {
    "line":   f"{sum(v[0] for v in line_by_scope.values())}/{sum(v[1] for v in line_by_scope.values())}",
    "branch": f"{sum(v[0] for v in br_by_scope.values())}/{sum(v[1] for v in br_by_scope.values())}",
    "toggle": f"{sum(v[0] for v in toggle_by_scope.values())}/{sum(v[1] for v in toggle_by_scope.values())}",
  },
}
Path('/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/coverage/work/per_scope.json').write_text(json.dumps(out,indent=2))
