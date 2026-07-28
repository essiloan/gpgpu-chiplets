#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-reset-test
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/fpv-reset-test_20260716_203733_3126359_646645
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj_reset_test -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/fpv_reset_test.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
