#!/usr/bin/env bash
# =============================================================================
# WP-LINK smoke_local.sh — bounded local Verilator compile + 3 TB self-test run.
#
# Per profile: Verilator 5.050 --timing + gcc-toolset-13 + -fcoroutines;
# observe via --public-flat-rw (TBs read DUT-internal signals).
# Bounded: 300s per TB; every TB emits BB_TEST_BEGIN/CHECK/END markers and
# exits via $finish. NEVER the full regression — package build proof only.
# =============================================================================
set -o pipefail

DESIGN_ROOT="/home/s8/Babel/designs/gpgpu_chiplets"
PKG="$DESIGN_ROOT/verification/runs/run-1784532406/work/WP-LINK"
OUT="$PKG/run/smoke_out"
mkdir -p "$OUT"

# Native Verilator + gcc-13 (per memory verilator_timing_gcc13_recipe + contract).
VR=/home/s8/.local/bin/verilator
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
  # shellcheck disable=SC1091
  source /opt/rh/gcc-toolset-13/enable
fi

RTL_M11="$DESIGN_ROOT/rtl/io/hipi_endpoint.sv"
RTL_M12="$DESIGN_ROOT/rtl/io/hipi_mem_cdc_bridge.sv"
RTL_M13="$DESIGN_ROOT/rtl/ctrl/hipi_ctrl_cdc_bridge.sv"

declare -A TBS=(
  [tb_hipi_endpoint]="$RTL_M11"
  [tb_hipi_mem_cdc]="$RTL_M12"
  [tb_hipi_ctrl_cdc]="$RTL_M13"
)

rc_overall=0
for tb in "${!TBS[@]}"; do
  rtl="${TBS[$tb]}"
  obj="$OUT/obj_${tb}"
  rm -rf "$obj"; mkdir -p "$obj"
  tb_path="$PKG/src/${tb}.sv"

  echo "==================================================================="
  echo "[smoke] building+running $tb  (RTL=$rtl)"
  echo "==================================================================="

  # Step 1: Verilate (compile SV → C++).
  "$VR" --timing --binary --public-flat-rw \
        -Wno-UNOPTFLAT -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM \
        -Wno-UNUSED -Wno-PINMISSING -Wno-MULTIDRIVEN -Wno-LATCH \
        -Wno-FATAL \
        --top-module "$tb" \
        -Mdir "$obj" \
        -CFLAGS -fcoroutines \
        --build \
        -o "V${tb}" \
        "$rtl" "$PKG/src/bb_marker.svh" "$tb_path" \
        > "$OUT/${tb}.verilate.log" 2>&1
  rc_v=$?

  if [ "$rc_v" -ne 0 ]; then
    echo "[smoke] VERILATE FAILED rc=$rc_v  see $OUT/${tb}.verilate.log"
    tail -n 30 "$OUT/${tb}.verilate.log"
    rc_overall=1
    continue
  fi

  # Step 2: run the simulation binary with a finite wall-clock timeout.
  timeout 300 "$obj/V${tb}" > "$OUT/${tb}.sim.log" 2>&1
  rc_s=$?
  if [ "$rc_s" -ne 0 ]; then
    echo "[smoke] SIM rc=$rc_s for $tb (124=timeout). tail:"
    tail -n 30 "$OUT/${tb}.sim.log"
    rc_overall=1
    continue
  fi

  if ! grep -q "BB_TEST_BEGIN" "$OUT/${tb}.sim.log" || ! grep -q "BB_TEST_END" "$OUT/${tb}.sim.log"; then
    echo "[smoke] MISSING markers for $tb (see $OUT/${tb}.sim.log)"
    rc_overall=1
    continue
  fi

  # Count pass vs fail BB_CHECK lines.
  pf=$(grep -c "status=fail" "$OUT/${tb}.sim.log" || true)
  echo "[smoke] $tb OK  (BB_CHECK status=fail count=$pf)"
  if [ "$pf" -gt 0 ]; then
    rc_overall=1
  fi
done

echo "==================================================================="
echo "[smoke] overall rc=$rc_overall"
exit "$rc_overall"
