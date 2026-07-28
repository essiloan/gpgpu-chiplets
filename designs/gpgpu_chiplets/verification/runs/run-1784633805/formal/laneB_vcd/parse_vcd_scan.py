import gzip, sys
f=sys.argv[1]
GHOST=")7"; LATV="m-"; RST="!"; CLK=",7"
def pad64(s):
    s=s.strip()
    if len(s)>=64: return s[-64:]
    ext='0' if (s and s[0] in '01') else (s[0] if s else 'x')
    return ext*(64-len(s))+s
vals={GHOST:'x'*64,LATV:'x'*64,RST:'x',CLK:'x'}
t=0; snaps={}
def flush(tt): snaps[tt]=(pad64(vals[GHOST]),pad64(vals[LATV]),vals[RST],vals[CLK])
for line in gzip.open(f,'rt'):
    line=line.rstrip('\n')
    if not line: continue
    if line[0]=='#': flush(t); t=int(line[1:]); continue
    if line[0] in 'bB':
        p=line.split(); vals[p[1]]=p[0][1:]
    elif line[0] in '01xz': vals[line[1:]]=line[0]
flush(t)
times=sorted(snaps)
pos=[tt for tt in times if snaps[tt][3]=='1']
def report(orient):
    ci = 0 if orient=='char0' else 63
    viols=[]
    for tt in pos:
        g,l,r,c=snaps[tt]
        gi,li=g[ci],l[ci]
        if r=='1' and gi in '01' and li in '01' and gi==li:
            viols.append((tt,gi,li))
    print(f"[{orient}] SV-index0 -> vcd char{ci}: violation posedges(rst=1)={len(viols)}")
    for v in viols[:6]: print(f"    t={v[0]} ghost0={v[1]} lat0={v[2]}")
    # also print first 6 posedges values
    print(f"    first 8 posedges (t,rst,ghost0,lat0):")
    for tt in pos[:8]:
        g,l,r,c=snaps[tt]; print(f"      t={tt} rst={r} g0={g[ci]} l0={l[ci]}")
report('char0'); report('char63')
