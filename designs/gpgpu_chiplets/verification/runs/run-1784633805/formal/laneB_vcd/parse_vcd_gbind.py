import gzip, sys
f = sys.argv[1]
# GBIND codes
CLK=",7"; GHOST=")7"; LATV="m-"; RST="!"
vals={CLK:'x',GHOST:'x',LATV:'x',RST:'x'}
cur_t=0
def getbit0(s):
    # vector printed MSB-first; declared [0:63] so index0 = leftmost char.
    s=s.strip()
    if s in ('x','z','0','1'): return s
    return s[0] if s else 'x'
rows=[]
op=gzip.open(f,'rt')
lastclk='x'
cyc=0
for line in op:
    line=line.rstrip('\n')
    if not line: continue
    if line[0]=='#':
        cur_t=int(line[1:]); continue
    if line[0] in 'bB':
        # vector: "b<bits> <code>"
        parts=line.split()
        bits=parts[0][1:]; code=parts[1]
        if code in vals: vals[code]=bits
    elif line[0] in '01xz':
        code=line[1:]; vals[code]=line[0]
    else:
        continue
    # detect rising clock edge on CLK
    if CLK in vals:
        c=vals[CLK]
        if c=='1' and lastclk=='0':
            cyc+=1
            g0=getbit0(vals[GHOST]); l0=getbit0(vals[LATV])
            rows.append((cyc,cur_t,vals[RST],g0,l0))
        lastclk=c
# print last 12 posedge samples
print("cyc  time    rst ghost0 lat0  GBIND(g0==!l0)?")
for r in rows[-12:]:
    cyc,t,rst,g0,l0=r
    ok = (g0!=l0)  # ghost0 should equal !lat0 i.e. differ from lat0
    print(f"{cyc:5d} {t:6d}  {rst}    {g0}     {l0}    {'OK' if ok else 'VIOLATION'}")
# find first violation with rst=1
print("--- first VIOLATION cycles (rst=1) ---")
n=0
for r in rows:
    cyc,t,rst,g0,l0=r
    if rst=='1' and g0!='x' and l0!='x' and g0==l0:
        print(f"  cyc={cyc} time={t} ghost0={g0} lat0={l0}")
        n+=1
        if n>=6: break
print(f"total posedges captured: {len(rows)}")
