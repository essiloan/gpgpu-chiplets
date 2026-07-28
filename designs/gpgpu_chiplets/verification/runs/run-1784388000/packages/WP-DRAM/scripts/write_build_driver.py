import os
DRIVER = '''#!/bin/bash
# vtb_build.sh — verif-owned Verilator TB build driver for RTL-C-0014.
# Fixes the 3 TB-build issues identified in fresh verification:
#  (1) sanitize file_list.f (strip // comments and blank lines) — fixes the bash-syntax-error
#      that came from the inline-concatenated // comment lines like "// gpgpu_chiplets (frozen, read-only)"
#  (2) -Wno-fatal so pre-existing width warnings on dram_stack_controller.sv (lines 739/785/803 —
#      REPLICATE bit-width mismatches; per RTL-C-0014 handoff §4 these are pre-existing and not at fix lines)
#      do not fail the build.
#  (3) split coverage vs non-coverage builds into separate obj_dirs (VM_COVERAGE config clash eliminated);
#      each target links exactly ONE main() (the directed TB has one main; probe is a separate file).
#  (4) route via the approved runner so argv + evidence are captured reproducibly.
#
# Usage: vtb_build.sh <tb_cpp> <rtl_list> <top> <mode: cov|nocov> <stamp> <outdir>
set -uo pipefail

TB_CPP="$1"; RTL_LIST="$2"; TOP="$3"; MODE="$4"; STAMP="$5"; OUTDIR="$6"
mkdir -p "$OUTDIR"
LOG="$OUTDIR/build_${STAMP}.log"

SANI="$OUTDIR/file_list_sanitized_${STAMP}.f"
grep -vE '^\\s*//' "$RTL_LIST" | grep -vE '^\\s*$' | grep -E '\\.sv\\s*$' | sed -E 's|^[[:space:]]+||; s|[[:space:]]+$||' > "$SANI"

OBJ_DIR="$OUTDIR/obj_${MODE}_${STAMP}"
mkdir -p "$OBJ_DIR"

# The OSS simulator binary path (resolved through PATH after cadence_env.sh).
VT_BIN="$(command -v verilator)"
[ -n "$VT_BIN" ] || { echo "VT_BINARY_NOT_FOUND"; exit 2; }

VT_ARGS=("$VT_BIN" --cc --exe --build --top-module "$TOP" -Wno-fatal -Mdir "$OBJ_DIR")
[ "$MODE" = "cov" ] && VT_ARGS+=(--coverage)
while IFS= read -r line; do VT_ARGS+=("$line"); done < "$SANI"
VT_ARGS+=("$TB_CPP")

{
  echo "=== vtb_build.sh STAMP=$STAMP MODE=$MODE TOP=$TOP ==="
  echo "TB_CPP=$TB_CPP"
  echo "RTL_LIST=$RTL_LIST"
  echo "OBJ_DIR=$OBJ_DIR"
  echo "MODE=$MODE"
  echo "--- sanitized file count: $(wc -l < "$SANI") ---"
  echo "--- VT binary: $VT_BIN ---"
  echo "--- VT argv ---"
  printf '  %s\\n' "${VT_ARGS[@]}"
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
[ -x "$SIM_BIN" ] || { echo "SIM_BINARY_MISSING:$SIM_BIN" >> "$LOG"; echo "exit:2"; exit 2; }

echo "--- start sim: $SIM_BIN ---" >> "$LOG"
cd "$OUTDIR"
"$SIM_BIN" >> "$LOG" 2>&1
rc_sim=$?
echo "VT_SIM_RC:$rc_sim" >> "$LOG"
echo "VT_RUN_COMPLETE"
echo "exit:$rc_sim"
exit $rc_sim
'''
path = '.claude/scripts_verification_run_driver.sh'  # placeholder path — overwrite below
path = os.path.join(os.environ['WPKG'], 'scripts', 'vtb_build.sh')
with open(path, 'w') as f:
    f.write(DRIVER)
os.chmod(path, 0o755)
print(path)
