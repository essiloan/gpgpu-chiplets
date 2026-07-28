#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-miter
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/jg_proj_miter_job_logs/fpv-miter_20260721_124615_1596891_645739
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/jg_proj_miter -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/fpv_miter.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
