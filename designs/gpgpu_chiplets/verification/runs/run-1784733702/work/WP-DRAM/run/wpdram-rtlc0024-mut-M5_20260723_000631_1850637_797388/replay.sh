#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-M5
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-M5_20260723_000631_1850637_797388
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S14 M5
rc=$?
echo "exit:$rc"
exit "$rc"
