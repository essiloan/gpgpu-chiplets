#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-P-COMPUTE-debug
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/fpv-P-COMPUTE-debug_20260716_203145_3095510_656879
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj_debug -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/fpv_debug.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
