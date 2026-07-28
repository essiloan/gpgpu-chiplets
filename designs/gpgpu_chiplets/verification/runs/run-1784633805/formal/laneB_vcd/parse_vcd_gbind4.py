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
# find any changes in the full vectors across posedges
def diffbits(a,b): return [i for i in range(64) if a[i]!=b[i]]
print("=== posedge-to-posedge changes in lat_valid_q / ghost_valid (full 64b) ===")
prevl=prevg=None
for tt in pos:
    g,l,r,c=snaps[tt]
    if prevl is not None:
        dl=diffbits(prevl,l); dg=diffbits(prevg,g)
        if dl or dg:
            print(f"t={tt} rst={r}  lat_changed_bitpos(MSB=idx0)={dl}  ghost_changed={dg}")
    prevl,prevg=l,g
print(f"total posedges={len(pos)} first={pos[0]} last={pos[-1]}")
# show the full last-3 posedge index0 & index63 for orientation
print("=== orientation check: last 3 posedges, leftmost(char0) and rightmost(char63) of each vec ===")
for tt in pos[-3:]:
    g,l,r,c=snaps[tt]
    print(f"t={tt} lat[char0]={l[0]} lat[char63]={l[63]} ghost[char0]={g[0]} ghost[char63]={g[63]}")
