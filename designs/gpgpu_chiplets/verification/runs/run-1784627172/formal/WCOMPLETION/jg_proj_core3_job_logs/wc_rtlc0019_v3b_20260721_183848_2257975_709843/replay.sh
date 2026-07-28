#!/usr/bin/env bash
set -o pipefail
# replay for job wc_rtlc0019_v3b
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core3_job_logs/wc_rtlc0019_v3b_20260721_183848_2257975_709843
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core3 -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
