#!/usr/bin/env bash
set -o pipefail
# replay for job fpv-M13HIPI-r1784833792
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/jobs/runs/fpv-M13HIPI-r1784833792_20260724_043426_2483010_481456
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/run_jg_clean_proxy.py /data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv_proj -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv.tcl
rc=$?
echo "exit:$rc"
exit "$rc"
