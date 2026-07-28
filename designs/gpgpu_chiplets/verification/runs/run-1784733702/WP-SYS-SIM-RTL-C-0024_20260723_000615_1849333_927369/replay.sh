#!/usr/bin/env bash
set -o pipefail
# replay for job WP-SYS-SIM-RTL-C-0024
cd designs/gpgpu_chiplets/verification/runs/run-1784733702/WP-SYS-SIM-RTL-C-0024_20260723_000615_1849333_927369
bash -c 'cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/build && source /opt/rh/gcc-toolset-13/enable && exec ./vsys +verilator+rand+reset+2'
rc=$?
echo "exit:$rc"
exit "$rc"
