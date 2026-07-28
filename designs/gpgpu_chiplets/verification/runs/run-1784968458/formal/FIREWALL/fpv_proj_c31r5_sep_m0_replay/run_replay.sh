#!/bin/bash
cd /home/s8/Babel
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY ftp_proxy FTP_PROXY no_proxy NO_PROXY
JG=/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg
$JG -fpv -batch -no_wait -proj /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay -tcl /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/fpv_replay_sep_m0.tcl > /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/jg.out 2>&1
echo "EXIT_CODE=$?" >> /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/jg.out
