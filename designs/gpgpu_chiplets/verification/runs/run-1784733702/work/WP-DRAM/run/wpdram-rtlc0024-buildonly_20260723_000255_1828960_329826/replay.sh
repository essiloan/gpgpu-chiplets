#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-buildonly
cd designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-buildonly_20260723_000255_1828960_329826
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh buildonly
rc=$?
echo "exit:$rc"
exit "$rc"
