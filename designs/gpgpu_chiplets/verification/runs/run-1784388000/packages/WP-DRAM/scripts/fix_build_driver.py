import os
p = os.path.join(os.environ['WPKG'], 'scripts', 'vtb_build.sh')
with open(p) as f:
    s = f.read()
# Replace the top to ensure OUTDIR is created BEFORE LOG is opened
s2 = s.replace(
    'mkdir -p "$OUTDIR"\nLOG="$OUTDIR/build_${STAMP}.log"',
    'mkdir -p "$OUTDIR"\nLOG="$OUTDIR/build_${STAMP}.log"'
)
# Add an explicit mkdir for OUTDIR at the very top (already there). The bug is the path mismatch when
# called from outside the verif dir. Switch to absolute OUTDIR by resolving it before opening LOG.
s2 = s.replace(
    'TB_CPP="$1"; RTL_LIST="$2"; TOP="$3"; MODE="$4"; STAMP="$5"; OUTDIR="$6"\nmkdir -p "$OUTDIR"',
    'TB_CPP="$1"; RTL_LIST="$2"; TOP="$3"; MODE="$4"; STAMP="$5"; OUTDIR="$6"\nmkdir -p "$OUTDIR" || { echo "MKDIR_FAILED:$OUTDIR"; exit 2; }\nOUTDIR="$(cd "$OUTDIR" && pwd)"'
)
with open(p, 'w') as f:
    f.write(s2)
print('patched', p)
