#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-M8
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-M8_20260723_000713_1854492_641659
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S15 M8
rc=$?
echo "exit:$rc"
exit "$rc"
