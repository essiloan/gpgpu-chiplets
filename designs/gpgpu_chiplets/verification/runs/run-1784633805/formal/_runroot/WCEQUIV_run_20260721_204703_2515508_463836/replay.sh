#!/usr/bin/env bash
set -o pipefail
# replay for job WCEQUIV_run
cd designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/_runroot/WCEQUIV_run_20260721_204703_2515508_463836
jg -fpv -batch -no_wait /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCEQUIV/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
