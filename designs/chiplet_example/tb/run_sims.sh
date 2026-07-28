#!/usr/bin/env bash
# run_sims.sh — compile + run each chiplet TB with verilator 5.050 --timing
# (g++13 from gcc-toolset-13 for C++20 coroutine support) and coverage.
# Falls back to iverilog 13.0 if verilator chokes on a TB construct.
set -u
source ~/.local/eda-tools/eda_env.sh

ROOT=/home/s8/Babel
DESIGN=$ROOT/designs/chiplet
RTL_DIR=$DESIGN/rtl
TB_DIR=$DESIGN/tb
OUT_DIR=$DESIGN/sim_results
mkdir -p "$OUT_DIR"

# g++13 for verilator --timing coroutine support
GCC13=/opt/rh/gcc-toolset-13/root/usr/bin/g++
VEXTRA_PATH=/opt/rh/gcc-toolset-13/root/usr/bin

# RTL source per TB (minimal closure for that TB's DUT)
declare -A TB_FILES
TB_FILES[tb_bridge_pkg_axi_size]="$RTL_DIR/memory_d2d_bridge/bridge_pkg.sv"
TB_FILES[tb_addr_decode_48to28]="$RTL_DIR/memory_proxy_model/addr_decode_48to28.sv"
TB_FILES[tb_bb_two_ff_sync]="$RTL_DIR/cbb/bb_two_ff_sync.sv"
TB_FILES[tb_bb_sync_fifo]="$RTL_DIR/cbb/bb_sync_fifo.sv"
TB_FILES[tb_width_adapter_1024_128]="$RTL_DIR/memory_d2d_bridge/width_adapter_1024_128.sv"
TB_FILES[tb_addr_window_remap]="$RTL_DIR/memory_d2d_bridge/addr_window_remap.sv"
TB_FILES[tb_bridge_error_mapper]="$RTL_DIR/memory_d2d_bridge/bridge_error_mapper.sv"
TB_FILES[tb_bridge_csr_block]="$RTL_DIR/memory_d2d_bridge/bridge_csr_block.sv"
TB_FILES[tb_outstanding_tracker]="$RTL_DIR/memory_d2d_bridge/outstanding_tracker.sv"
TB_FILES[tb_source_id_table]="$RTL_DIR/memory_d2d_bridge/source_id_table.sv"
TB_FILES[tb_memory_d2d_bridge]="$RTL_DIR/memory_d2d_bridge/bridge_pkg.sv $RTL_DIR/memory_d2d_bridge/addr_window_remap.sv $RTL_DIR/memory_d2d_bridge/width_adapter_1024_128.sv $RTL_DIR/memory_d2d_bridge/source_id_table.sv $RTL_DIR/memory_d2d_bridge/outstanding_tracker.sv $RTL_DIR/memory_d2d_bridge/bridge_error_mapper.sv $RTL_DIR/memory_d2d_bridge/bridge_csr_block.sv $RTL_DIR/memory_d2d_bridge/memory_d2d_bridge.sv"
TB_FILES[tb_axi_burst_reshape]="$RTL_DIR/memory_proxy_model/axi_burst_reshape.sv"
TB_FILES[tb_proxy_csr_block]="$RTL_DIR/memory_proxy_model/proxy_csr_block.sv"
TB_FILES[tb_hipi_csr_block]="$RTL_DIR/hipi_endpoint/hipi_csr_block.sv"
TB_FILES[tb_hipi_link_layer]="$RTL_DIR/hipi_endpoint/hipi_link_layer.sv"
TB_FILES[tb_hipi_logic_phy]="$RTL_DIR/hipi_endpoint/hipi_logic_phy.sv"
TB_FILES[tb_hipi_elec_phy_model]="$RTL_DIR/hipi_endpoint/hipi_elec_phy_model.sv"
TB_FILES[tb_hipi_protocol_loopback]="$RTL_DIR/hipi_endpoint/hipi_protocol_layer.sv"
TB_FILES[tb_control_plane_master]="$RTL_DIR/control_plane_master/control_plane_master.sv"
TB_FILES[tb_debug_dfx_plane]="$RTL_DIR/debug_dfx_plane/debug_dfx_plane.sv"

PASS_COUNT=0
FAIL_COUNT=0
FAILED_LIST=()

for tb in "${!TB_FILES[@]}"; do
    tbfile="$TB_DIR/${tb}.sv"
    rtl="${TB_FILES[$tb]}"
    logfile="$OUT_DIR/${tb}.log"
    vbuild_dir="$OUT_DIR/vbuild_${tb}"
    # Clean vbuild dir (mv old aside if exists, then recreate)
    if [ -d "$vbuild_dir" ]; then mv "$vbuild_dir" "$OUT_DIR/_vbuild_old_${tb}_$$" 2>/dev/null || true; fi
    mkdir -p "$vbuild_dir"

    echo "============================================================"
    echo "RUN: $tb"

    # Generate a per-TB C++ main (avoids macro stringize issues with #include)
    vclass="V${tb}"
    cat > "$vbuild_dir/${tb}_main.cpp" <<EOF
#include "verilated.h"
#include "verilated_timing.h"
#include "${vclass}.h"
#include <memory>
int main(int argc, char** argv) {
    VerilatedContext* ctxp = new VerilatedContext;
    ctxp->commandArgs(argc, argv);
    std::unique_ptr<${vclass}> topp = std::make_unique<${vclass}>(ctxp);
    // --timing scheduler: advance time one timeprecision per iteration so that
    // SV '#N' delays and '@(posedge clk)' event controls resolve. 10M cyc cap.
    uint64_t limit = 10000000;
    while (!ctxp->gotFinish() && ctxp->time() < limit) {
        topp->eval();
        ctxp->timeInc(1);
    }
    topp->final();
    // Write coverage to a per-TB file (default coverage.dat goes to CWD).
    VerilatedCov::write("coverage_${tb}.dat");
    return 0;
}
EOF

    set +e
    PATH=$VEXTRA_PATH:$PATH \
    CXX=$GCC13 \
    verilator --cc --exe --timing \
        -Mdir "$vbuild_dir" \
        --coverage --coverage-user --coverage-line --coverage-toggle \
        -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED \
        -Wno-CASEINCOMPLETE -Wno-UNDRIVEN -Wno-PINMISSING -Wno-IMPLICIT \
        -Wno-LITENDIAN -Wno-DECLFILENAME -Wno-EOFNEWLINE -Wno-TIMESCALEMOD \
        -Wno-MULTITOP \
        -top-module "$tb" \
        -CFLAGS -O2 -CFLAGS "-std=c++20" \
        $rtl "$tbfile" "$vbuild_dir/${tb}_main.cpp" \
        >"$logfile" 2>&1
    # verilator --build runs make internally; ensure make uses g++13
    PATH=$VEXTRA_PATH:$PATH make -C "$vbuild_dir" -f V${tb}.mk -j 2 \
        CXX=$GCC13 CXXFLAGS="-O2 -std=c++20" >>"$logfile" 2>&1
    VSTAT=$?
    set -e

    if [ $VSTAT -ne 0 ] || [ ! -x "$vbuild_dir/V${tb}" ]; then
        echo "  verilator build failed; falling back to iverilog"
        set +e
        iverilog -g2012 -Wall -o "$vbuild_dir/${tb}.vvp" $rtl "$tbfile" >>"$logfile" 2>&1
        ISTAT=$?
        if [ $ISTAT -ne 0 ]; then
            echo "  iverilog compile failed ($ISTAT)"
            FAIL_COUNT=$((FAIL_COUNT+1))
            FAILED_LIST+=("$tb:compile_fail")
            echo "FAIL" > "$OUT_DIR/${tb}.status"
            continue
        fi
        set -e
        set +e
        timeout 120 vvp "$vbuild_dir/${tb}.vvp" >>"$logfile" 2>&1
        RSTAT=$?
        set -e
    else
        set +e
        # Run from vbuild_dir so coverage_${tb}.dat lands there (CWD-relative).
        timeout 280 "$vbuild_dir/V${tb}" >>"$logfile" 2>&1
        RSTAT=$?
        set -e
        # The binary writes coverage_${tb}.dat to its CWD. Also check repo root
        # (where the script's outer shell runs) in case CWD differed.
        for d in "$vbuild_dir" "$ROOT" "$OUT_DIR"; do
            if [ -f "$d/coverage_${tb}.dat" ]; then
                cp "$d/coverage_${tb}.dat" "$OUT_DIR/coverage_${tb}.dat" 2>/dev/null || true
            fi
        done
    fi

    # A TB passes ONLY if it exited cleanly (rc==0), printed at least one PASS
    # verdict, AND printed NO FAIL lines. The previous `grep -q PASS`-only check
    # marked tb_memory_d2d_bridge as PASS even though it printed
    # "FAIL FTP-058 ... FAIL FTP-009 ... TB_MEMORY_D2D_BRIDGE: FAIL (2 errors)"
    # — any PASS line masked the failures. Every TB prints "FAIL ..." on any
    # failed check, so absence of FAIL lines is the trustworthy criterion.
    if [ $RSTAT -eq 0 ] && grep -q "PASS" "$logfile" 2>/dev/null && ! grep -q "FAIL" "$logfile" 2>/dev/null; then
        echo "  RESULT: PASS"
        PASS_COUNT=$((PASS_COUNT+1))
        echo "PASS" > "$OUT_DIR/${tb}.status"
    else
        echo "  RESULT: FAIL (rc=$RSTAT)"
        FAIL_COUNT=$((FAIL_COUNT+1))
        FAILED_LIST+=("$tb")
        echo "FAIL" > "$OUT_DIR/${tb}.status"
        tail -12 "$logfile" | sed 's/^/    /'
    fi
done

echo "============================================================"
echo "SUMMARY: pass=$PASS_COUNT fail=$FAIL_COUNT total=$((PASS_COUNT+FAIL_COUNT))"
if [ $FAIL_COUNT -gt 0 ]; then
    echo "FAILED:"
    for f in "${FAILED_LIST[@]}"; do echo "  - $f"; done
fi
echo "$PASS_COUNT $FAIL_COUNT $((PASS_COUNT+FAIL_COUNT))" > "$OUT_DIR/_summary.txt"
