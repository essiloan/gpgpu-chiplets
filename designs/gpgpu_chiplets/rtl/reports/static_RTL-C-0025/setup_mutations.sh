#!/bin/bash
set -euo pipefail
BASE=/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0025
MUT=$BASE/mutations
CRM=/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0025/src/rtl/ctrl/clock_reset_manager.sv
LSC=/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0025/src/rtl/ctrl/local_system_controller.sv
CJ=$BASE/jobs/wpsys_compile_job.json
SJ=$BASE/jobs/wpsys_sim_job.json
WF=$BASE/src/wp_sys.f

setup() {
  local m=$1 tgt=$2 base_tgt d
  base_tgt=$(basename "$tgt")
  d=$MUT/$m
  mkdir -p "$d/build"
  cp -f "$tgt" "$d/$base_tgt"
  sed "s#${tgt}#${d}/${base_tgt}#" "$WF" > "$d/wp_sys_${m}.f"
  sed -e "s#RTL-C-0025-WPSYS-COMPILE#RTL-C-0025-MUT-${m}-COMPILE#" \
      -e "s#${BASE}/build#${d}/build#g" \
      -e "s#${BASE}/src/wp_sys.f#${d}/wp_sys_${m}.f#g" \
      "$CJ" > "$d/compile_${m}.json"
  sed -e "s#RTL-C-0025-WPSYS-SIM#RTL-C-0025-MUT-${m}-SIM#" \
      -e "s#${BASE}/build#${d}/build#g" \
      "$SJ" > "$d/sim_${m}.json"
  echo "scaffolded $m -> $d ($base_tgt)"
}

setup m1 "$CRM"; setup m2 "$CRM"; setup m3 "$CRM"
setup m4 "$LSC"; setup m5 "$CRM"; setup m6 "$CRM"

sed -i "224s/if (qual_sys_r) begin/if (reset_release_req[0]) begin/" "$MUT/m1/clock_reset_manager.sv"
sed -i "224s/if (qual_sys_r) begin/if (1'b1) begin/"                  "$MUT/m2/clock_reset_manager.sv"
sed -i "297s#rst_sys_sync\[1\]#sys_rst_src#"                          "$MUT/m3/clock_reset_manager.sv"
sed -i "129s/= reset_req_r;/= 4'b1111;/"                              "$MUT/m4/local_system_controller.sv"
sed -i "347s/ \&\& !epoch_inc_done//"                                 "$MUT/m5/clock_reset_manager.sv"
sed -i -e "232s/reset_release_req\[1\]/reset_release_req[3]/" \
       -e "234s/reset_release_req\[1\]/reset_release_req[3]/"         "$MUT/m6/clock_reset_manager.sv"

echo "=== perturbation verification (mutated line) ==="
echo "-- m1 L224 --"; sed -n '224p' "$MUT/m1/clock_reset_manager.sv"
echo "-- m2 L224 --"; sed -n '224p' "$MUT/m2/clock_reset_manager.sv"
echo "-- m3 L297 --"; sed -n '297p' "$MUT/m3/clock_reset_manager.sv"
echo "-- m4 L129 --"; sed -n '129p' "$MUT/m4/local_system_controller.sv"
echo "-- m5 L347 --"; sed -n '347p' "$MUT/m5/clock_reset_manager.sv"
echo "-- m6 L232/234 --"; sed -n '232p;234p' "$MUT/m6/clock_reset_manager.sv"
