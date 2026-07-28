#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MR1
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MR1_20260723_000917_1864734_153480
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S18 MR1
rc=$?
echo "exit:$rc"
exit "$rc"
