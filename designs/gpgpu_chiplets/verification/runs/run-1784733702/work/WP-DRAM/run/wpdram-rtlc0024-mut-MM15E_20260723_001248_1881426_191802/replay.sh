#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MM15E
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MM15E_20260723_001248_1881426_191802
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S17 MM15E
rc=$?
echo "exit:$rc"
exit "$rc"
