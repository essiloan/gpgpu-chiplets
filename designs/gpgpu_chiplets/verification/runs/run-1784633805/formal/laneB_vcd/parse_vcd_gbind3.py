import gzip, sys
f=sys.argv[1]
GHOST=")7"; LATV="m-"; RST="!"; CLK=",7"
def pad64(s):
    # VCD left-extension: pad to 64 with ext of leftmost char (0/1->0, x->x, z->z)
    s=s.strip()
    if len(s)>=64: return s[-64:]
    ext = '0' if (s and s[0] in '01') else (s[0] if s else 'x')
    return ext*(64-len(s))+s
def idx0(s):  # reg [0:63] -> index0 is MSB = leftmost
    return pad64(s)[0]
vals={GHOST:'x',LATV:'x',RST:'x',CLK:'x'}
t=0
snaps={}
def flush(tt):
    snaps[tt]=(idx0(vals[GHOST]), idx0(vals[LATV]), vals[RST], vals[CLK])
for line in gzip.open(f,'rt'):
    line=line.rstrip('\n')
    if not line: continue
    if line[0]=='#':
        flush(t); t=int(line[1:]); continue
    if line[0] in 'bB':
        p=line.split(); vals[p[1]]=p[0][1:]
    elif line[0] in '01xz':
        vals[line[1:]]=line[0]
flush(t)
times=sorted(snaps)
print(" time    clk ghost0 lat0 rst   GBIND ghost0==!lat0")
for tt in times[-10:]:
    g,l,r,c=snaps[tt]
    if g in '01' and l in '01':
        ok = (g!=l)
        v='OK' if ok else 'VIOLATION'
    else: v='-'
    print(f"{tt:6d}    {c}   {g}     {l}    {r}    {v}")
