#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-P-DRAM
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/job_logs/fpv-P-DRAM_20260716_200455_3012887_659214
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/jg_proj -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
