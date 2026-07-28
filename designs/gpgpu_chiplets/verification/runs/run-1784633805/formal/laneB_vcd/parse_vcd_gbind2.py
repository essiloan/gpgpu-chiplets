import gzip, sys
f=sys.argv[1]
GHOST=")7"; LATV="m-"; RST="!"; CLK=",7"
def bit0(s):
    s=s.strip()
    if s in('x','z'): return s
    return s[0] if s else 'x'
# record value-change events by time for the two vectors + clk
vals={GHOST:None,LATV:None,RST:None,CLK:None}
t=0
# collect per-time snapshot of bit0(ghost), bit0(lat), rst, clk
series=[]  # (time, ghost0, lat0, rst, clk)
for line in gzip.open(f,'rt'):
    line=line.rstrip('\n')
    if not line: continue
    if line[0]=='#':
        # flush snapshot for previous time
        series.append((t, bit0(vals[GHOST]) if vals[GHOST] else 'x',
                          bit0(vals[LATV]) if vals[LATV] else 'x',
                          vals[RST], vals[CLK]))
        t=int(line[1:]); continue
    if line[0] in 'bB':
        p=line.split(); vals[p[1]]=p[0][1:]
    elif line[0] in '01xz':
        vals[line[1:]]=line[0]
series.append((t, bit0(vals[GHOST]) if vals[GHOST] else 'x',
                  bit0(vals[LATV]) if vals[LATV] else 'x', vals[RST], vals[CLK]))
# sample at posedge times: clk goes 1. Take snapshots where clk==1
pos=[s for s in series if s[4]=='1']
print("=== last 14 posedge snapshots (ghost0, lat0) — GBIND checks ghost0 == !lat0 ===")
print(" time   ghost0 lat0  rst  verdict(ghost0!=lat0 => OK)")
for s in pos[-14:]:
    t,g,l,r,c=s
    v = 'OK' if (g!='x' and l!='x' and g!=l) else ('VIOLATION' if (g!='x' and l!='x' and g==l) else '-')
    print(f"{t:6d}    {g}     {l}    {r}   {v}")
# raw lat0 transition points (last few)
print("=== lat_valid_q[0] raw transitions (time where bit0 changes) ===")
prev=None; trans=[]
for s in series:
    t,g,l,r,c=s
    if l!='x' and l!=prev:
        trans.append((t,prev,l)); prev=l
for tr in trans[-8:]:
    print(f"  t={tr[0]}  {tr[1]} -> {tr[2]}")
