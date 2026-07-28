#!/usr/bin/env bash
# Test: bb-hook-rtl-write-scope.sh correctly allows DRAM, rejects GPGPU, delegates others
set -euo pipefail
HOOK=".claude/hooks/bb-hook-rtl-write-scope.sh"
DESIGN="gpgpu_chiplets"
PASS=0; FAIL=0

# Hide the ownership manifest so Layer 2 (rtl_ownership.py) does not activate.
# This test validates Layer 1 (hard-deny pattern) only.
MANIFEST="designs/$DESIGN/rtl/rtl_ownership_manifest.json"
if [ -f "$MANIFEST" ]; then
    mv "$MANIFEST" "${MANIFEST}.test_hidden"
    trap 'mv "${MANIFEST}.test_hidden" "$MANIFEST" 2>/dev/null' EXIT
fi

run_hook() {
    local path="$1" expected="$2" desc="$3"
    local input="{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$path\"}}"
    local rc=0
    echo "$input" | bash "$HOOK" >/dev/null 2>&1 || rc=$?
    if [ "$rc" -eq "$expected" ]; then
        echo "PASS: $desc (exit=$rc)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: $desc (expected=$expected got=$rc)"
        FAIL=$((FAIL + 1))
    fi
}

# Test 1: GPGPU frozen — must reject (exit 2)
run_hook "designs/$DESIGN/rtl/gpgpu/top/GPU.sv" 2 "gpgpu frozen reject"

# Test 2: GPGPU subdir — must reject
run_hook "designs/$DESIGN/rtl/gpgpu/core/sm_wrapper.sv" 2 "gpgpu subdir reject"

# Test 3: DRAM — must NOT hard-reject (exit 0, delegated to manifest)
run_hook "designs/$DESIGN/rtl/dram/dram_stack_ctrl.sv" 0 "dram authorized-write allow"

# Test 4: Other RTL path — must pass through to manifest check
run_hook "designs/$DESIGN/rtl/ctrl/local_sys_ctrl.sv" 0 "ctrl path allow (no manifest=pass)"

# Test 5: Non-RTL path — should be ignored (exit 0)
run_hook "designs/$DESIGN/arch_spec/arch_doc.md" 0 "non-rtl ignored"

# Test 6: Out-of-scope design — should still reject gpgpu
run_hook "designs/other_design/rtl/gpgpu/foo.sv" 2 "other design gpgpu still frozen"

echo "---"
echo "Results: $PASS pass, $FAIL fail"
[ "$FAIL" -eq 0 ]
