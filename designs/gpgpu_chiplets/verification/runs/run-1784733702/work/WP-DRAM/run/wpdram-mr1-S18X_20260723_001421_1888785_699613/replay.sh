#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-mr1-S18X
cd designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-mr1-S18X_20260723_001421_1888785_699613
bash designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S18X MR1
rc=$?
echo "exit:$rc"
exit "$rc"
