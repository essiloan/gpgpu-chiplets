#!/bin/bash
# vtb_build.sh — verif-owned Verilator TB build driver for RTL-C-0014.
# Fixes:
#  (1) sanitize file_list.f (strip // comments and blank lines)
#  (2) -Wno-fatal so pre-existing width warnings on dram_stack_controller.sv
#      (lines 739/785/803 — REPLICATE bit-width mismatches, pre-existing per RTL-C-0014 handoff §4)
#      do not fail the build.
#  (3) split coverage vs non-coverage builds into separate obj_dirs (VM_COVERAGE config clash gone)
#  (4) exactly ONE main per sim target — caller passes ONE tb_cpp file.
#
# Usage: vtb_build.sh <tb_cpp> <rtl_list> <top> <mode: cov|nocov> <stamp> <outdir>
set -uo pipefail

TB_CPP="$1"
RTL_LIST="$2"
TOP="$3"
MODE="$4"
STAMP="$5"
OUTDIR="$6"

mkdir -p "$OUTDIR" || { echo "MKDIR_FAILED:$OUTDIR" >&2; exit 2; }
OUTDIR="$(cd "$OUTDIR" && pwd)"
LOG="$OUTDIR/build_${STAMP}.log"

SANI="$OUTDIR/file_list_sanitized_${STAMP}.f"
grep -vE '^[[:space:]]*//' "$RTL_LIST" | grep -vE '^[[:space:]]*$' | grep -E '\.sv[[:space:]]*$' | sed -E 's|^[[:space:]]+||; s|[[:space:]]+$||' > "$SANI"

OBJ_DIR="$OUTDIR/obj_${MODE}_${STAMP}"
mkdir -p "$OBJ_DIR"

VT_BIN="$(command -v verilator)"
[ -n "$VT_BIN" ] || { echo "VT_BINARY_NOT_FOUND" >&2; exit 2; }

VT_ARGS=("$VT_BIN" --cc --exe --build --top-module "$TOP" -Wno-fatal -Mdir "$OBJ_DIR")
if [ "$MODE" = "cov" ]; then
  VT_ARGS+=(--coverage)
fi
while IFS= read -r line; do
  [ -n "$line" ] && VT_ARGS+=("$line")
done < "$SANI"
VT_ARGS+=("$TB_CPP")

{
  echo "=== vtb_build.sh STAMP=$STAMP MODE=$MODE TOP=$TOP ==="
  echo "TB_CPP=$TB_CPP"
  echo "RTL_LIST=$RTL_LIST"
  echo "OUTDIR=$OUTDIR"
  echo "OBJ_DIR=$OBJ_DIR"
  echo "MODE=$MODE"
  echo "--- sanitized file count: $(wc -l < "$SANI") ---"
  echo "--- VT binary: $VT_BIN ---"
  echo "--- VT argv ---"
  printf '  %s\n' "${VT_ARGS[@]}"
  echo "--- start VT ---"
} > "$LOG"

"${VT_ARGS[@]}" >> "$LOG" 2>&1
rc_build=$?
echo "VT_BUILD_RC:$rc_build" >> "$LOG"
if [ $rc_build -ne 0 ]; then
  echo "VT_BUILD_FAILED:$rc_build"
  echo "exit:$rc_build"
  exit $rc_build
fi

SIM_BIN="$OBJ_DIR/V$TOP"
if [ ! -x "$SIM_BIN" ]; then
  echo "SIM_BINARY_MISSING:$SIM_BIN" >> "$LOG"
  echo "exit:2"
  exit 2
fi

echo "--- start sim: $SIM_BIN ---" >> "$LOG"
cd "$OUTDIR"
"$SIM_BIN" >> "$LOG" 2>&1
rc_sim=$?
echo "VT_SIM_RC:$rc_sim" >> "$LOG"
echo "VT_RUN_COMPLETE"
echo "exit:$rc_sim"
exit $rc_sim
