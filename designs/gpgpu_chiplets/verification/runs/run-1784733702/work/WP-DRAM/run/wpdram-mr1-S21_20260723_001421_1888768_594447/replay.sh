#!/usr/bin/env bash
set -o pipefail
# replay for job wpdram-mr1-S21
cd designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wpdram-mr1-S21_20260723_001421_1888768_594447
bash designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM/run/wp_dram_build.sh S21 MR1
rc=$?
echo "exit:$rc"
exit "$rc"
