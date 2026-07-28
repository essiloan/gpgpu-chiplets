#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-P-DRAM-miter
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter_proj_job_logs/fpv-P-DRAM-miter_20260718_021428_2801677_727816
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter_proj -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter/fpv_miter.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
