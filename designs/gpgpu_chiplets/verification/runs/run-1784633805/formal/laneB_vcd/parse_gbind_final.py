import gzip, sys
f=sys.argv[1]
GHOST=")7"; LATV="`5"; RST="!"; CLK=",7"   # all u_m14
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
times=sorted(snaps); pos=[tt for tt in times if snaps[tt][3]=='1']
for orient,ci in (('char0',0),('char63',63)):
    # find posedge-to-posedge lat0 toggles + property violations
    print(f"=== orient {orient} (SV idx0 <- vcd char{ci}) ===")
    prev=None; toggles=[]; viols=[]
    for tt in pos:
        g,l,r,c=snaps[tt]
        gi,li=g[ci],l[ci]
        if prev is not None and li in '01' and prev in '01' and li!=prev:
            toggles.append((tt,prev,li))
        if r=='1' and gi in '01' and li in '01' and gi==li:
            viols.append((tt,gi,li))
        prev=li
    print(f"  lat0 toggles: {toggles[:8]}  (total {len(toggles)})")
    print(f"  GBIND violations(rst=1,ghost0==lat0): {len(viols)}")
    for v in viols[:6]: print(f"     t={v[0]} ghost0={v[1]} lat0={v[2]}")
    # show window around first violation
    if viols:
        vt=viols[0][0]; idx=pos.index(vt)
        print("  window around first violation:")
        for tt in pos[max(0,idx-3):idx+2]:
            g,l,r,c=snaps[tt]; print(f"     t={tt} rst={r} ghost0={g[ci]} lat0={l[ci]}")
