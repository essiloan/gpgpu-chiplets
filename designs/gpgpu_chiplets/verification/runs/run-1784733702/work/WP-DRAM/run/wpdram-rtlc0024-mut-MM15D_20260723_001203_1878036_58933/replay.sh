#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MM15D
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MM15D_20260723_001203_1878036_58933
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S17 MM15D
rc=$?
echo "exit:$rc"
exit "$rc"
