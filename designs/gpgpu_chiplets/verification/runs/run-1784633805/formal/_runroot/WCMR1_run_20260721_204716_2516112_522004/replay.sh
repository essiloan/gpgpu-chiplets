#!/usr/bin/env bash
set -o pipefail
# replay for job WCMR1_run
cd designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/_runroot/WCMR1_run_20260721_204716_2516112_522004
jg -fpv -batch -no_wait /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCMR1/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
