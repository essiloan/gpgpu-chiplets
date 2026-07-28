#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MW1
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MW1_20260723_000755_1858122_913644
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S14_LAT MW1
rc=$?
echo "exit:$rc"
exit "$rc"
