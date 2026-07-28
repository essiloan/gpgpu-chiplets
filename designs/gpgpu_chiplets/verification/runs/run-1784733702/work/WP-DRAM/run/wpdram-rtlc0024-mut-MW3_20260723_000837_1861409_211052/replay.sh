#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MW3
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MW3_20260723_000837_1861409_211052
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S14_LAT MW3
rc=$?
echo "exit:$rc"
exit "$rc"
