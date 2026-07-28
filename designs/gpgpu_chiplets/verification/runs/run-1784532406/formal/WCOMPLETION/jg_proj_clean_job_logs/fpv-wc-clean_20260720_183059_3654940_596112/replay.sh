#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-wc-clean
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_clean_job_logs/fpv-wc-clean_20260720_183059_3654940_596112
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_clean -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
