#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-rtlc0024-S18
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-rtlc0024-S18_20260723_000446_1839409_532143
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/vobj_buildonly/wp_dram_sim +TEST=S18 +SEED=1 +ITERS=120 +CAND=RTL-C-0024
rc=$?
echo "exit:$rc"
exit "$rc"
