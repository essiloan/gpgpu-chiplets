#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-M1
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-M1_20260723_000550_1846944_615265
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S14 M1
rc=$?
echo "exit:$rc"
exit "$rc"
