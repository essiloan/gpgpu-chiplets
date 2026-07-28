#!/bin/bash
# vtb_build_trace.sh — like vtb_build.sh but adds -public-flat-rw so the TB can access internals.
set -uo pipefail
TB_CPP="$1"; RTL_LIST="$2"; TOP="$3"; STAMP="$4"; OUTDIR="$5"
mkdir -p "$OUTDIR" || { echo "MKDIR_FAILED" >&2; exit 2; }
OUTDIR="$(cd "$OUTDIR" && pwd)"
LOG="$OUTDIR/build_${STAMP}.log"
SANI="$OUTDIR/file_list_sanitized_${STAMP}.f"
grep -vE '^[[:space:]]*//' "$RTL_LIST" | grep -vE '^[[:space:]]*$' | grep -E '\.sv[[:space:]]*$' | sed -E 's|^[[:space:]]+||; s|[[:space:]]+$||' > "$SANI"
OBJ_DIR="$OUTDIR/obj_${STAMP}"
mkdir -p "$OBJ_DIR"
VT_BIN="$(command -v verilator)"
[ -n "$VT_BIN" ] || { echo "VT_BINARY_NOT_FOUND" >&2; exit 2; }
VT_ARGS=("$VT_BIN" --cc --exe --build --top-module "$TOP" -Wno-fatal -Wno-PINMISSING -Wno-UNOPTFLAT -Wno-INITIALDLY -public-flat-rw -Mdir "$OBJ_DIR")
while IFS= read -r line; do
  [ -n "$line" ] && VT_ARGS+=("$line")
done < "$SANI"
VT_ARGS+=("$TB_CPP")
{
  echo "=== vtb_build_trace STAMP=$STAMP TOP=$TOP ==="
  echo "--- VT argv ---"
  printf '  %s\n' "${VT_ARGS[@]}"
  echo "--- start VT ---"
} > "$LOG"
"${VT_ARGS[@]}" >> "$LOG" 2>&1
rc_build=$?
echo "VT_BUILD_RC:$rc_build" >> "$LOG"
if [ $rc_build -ne 0 ]; then echo "VT_BUILD_FAILED:$rc_build"; echo "exit:$rc_build"; exit $rc_build; fi
SIM_BIN="$OBJ_DIR/V$TOP"
if [ ! -x "$SIM_BIN" ]; then echo "SIM_BINARY_MISSING" >> "$LOG"; echo "exit:2"; exit 2; fi
echo "--- start sim ---" >> "$LOG"
cd "$OUTDIR"
"$SIM_BIN" >> "$LOG" 2>&1
rc_sim=$?
echo "VT_SIM_RC:$rc_sim" >> "$LOG"
echo "VT_RUN_COMPLETE"
echo "exit:$rc_sim"
exit $rc_sim
