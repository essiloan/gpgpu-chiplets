#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-mut-MM15A
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-mut-MM15A_20260723_001040_1870982_997246
bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S22 MM15A
rc=$?
echo "exit:$rc"
exit "$rc"
