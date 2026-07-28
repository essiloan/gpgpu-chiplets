#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-P-DRAM-mutation
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/job_logs/fpv-P-DRAM-mutation_20260716_222701_3396012_919974
/home/s8/Babel/.venv/bin/python /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/jg_proj -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/fpv_mutation.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
