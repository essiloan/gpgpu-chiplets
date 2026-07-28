#!/usr/bin/env bash
# Static-worker wrapper around the implementer's directed runner.
set -u
source /home/s8/Babel/.claude/scripts/cadence_env.sh >/dev/null 2>&1 || true
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
  source /opt/rh/gcc-toolset-13/enable
fi
bash /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/run_directed.sh
exit $?
