import gzip, sys
f=sys.argv[1]
# u_m14 codes
CLK="+7"  # find a u_m14 clk; fallback below
CODES={'wdisp':'b6','rdisp':'d6','scrub':'P6','latfree':']6','ctrl':'+4',
       'rblk':'N6','rdebt':'F6','rneed':'M6','rst':'!'}
# need a reliable clk in same file: use top-level clk (multiple). pick one that toggles a lot.
# scan for all 1-bit clk_mem codes
clkcodes=[]
for line in gzip.open(f,'rt'):
    line=line.rstrip('\n')
    if line.startswith('$var') and 'clk_mem' in line:
        clkcodes.append(line.split()[3])
    if line.startswith('$enddefinitions'): break
CLK=clkcodes[0]
vals={c:'x' for c in CODES.values()}; vals[CLK]='x'
def norm(v): return v
t=0; snaps={}
def flush(tt):
    snaps[tt]={k:vals[c] for k,c in CODES.items()}; snaps[tt]['clk']=vals[CLK]
for line in gzip.open(f,'rt'):
    line=line.rstrip('\n')
    if not line: continue
    if line[0]=='#': flush(t); t=int(line[1:]); continue
    if line[0] in 'bB':
        p=line.split()
        if p[1] in vals: vals[p[1]]=p[0][1:]
    elif line[0] in '01xz':
        if line[1:] in vals: vals[line[1:]]=line[0]
flush(t)
times=sorted(snaps); pos=[tt for tt in times if snaps[tt]['clk']=='1']
def b(x): return x if x in '01' else 'x'
# ST_READY = 010 = decimal 2
def branch(s):
    lf=b(s['latfree']); rdy = (s['ctrl'] in ('10','010')) 
    rblk0 = (s['rblk'] in ('0','000000','0'*6) or s['rblk']=='0')
    def one(dem):
        return (dem=='1' and lf=='1' and rdy and rblk0)
    w=one(b(s['wdisp'])); r=one(b(s['rdisp'])); sc=one(b(s['scrub']))
    return w,r,sc
print(" t     rst ctrl latf wdisp rdisp scrub rblk  | W R S (onehot0?)")
viols=[]
for tt in pos:
    s=snaps[tt]
    w,r,sc=branch(s)
    cnt=sum(1 for x in (w,r,sc) if x)
    oh0 = cnt<=1
    if s['rst']=='1' and not oh0: viols.append(tt)
# print last 8 + all violations window
for tt in pos[-8:]:
    s=snaps[tt]; w,r,sc=branch(s); cnt=sum(1 for x in(w,r,sc) if x)
    print(f"{tt:6d}  {s['rst']}  {s['ctrl']:>3} {b(s['latfree'])}   {b(s['wdisp'])}    {b(s['rdisp'])}    {b(s['scrub'])}   {s['rblk']:>3} | {int(w)} {int(r)} {int(sc)}  {'OK' if cnt<=1 else 'MULTI-HOT'}")
print(f"=== onehot0 VIOLATIONS (rst=1): {len(viols)} ===")
for tt in viols[:6]:
    s=snaps[tt]; w,r,sc=branch(s)
    print(f"  t={tt} ctrl={s['ctrl']} latfree={b(s['latfree'])} rblk={s['rblk']} rdebt={s['rdebt']} rneed={s['rneed']} | wdisp={b(s['wdisp'])} rdisp={b(s['rdisp'])} scrub={b(s['scrub'])} -> W={int(w)} R={int(r)} S={int(sc)}")
