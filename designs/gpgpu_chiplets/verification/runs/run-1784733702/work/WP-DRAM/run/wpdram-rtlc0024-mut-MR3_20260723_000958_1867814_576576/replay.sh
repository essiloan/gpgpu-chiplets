#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MR3
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MR3_20260723_000958_1867814_576576
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S17 MR3
rc=$?
echo "exit:$rc"
exit "$rc"
