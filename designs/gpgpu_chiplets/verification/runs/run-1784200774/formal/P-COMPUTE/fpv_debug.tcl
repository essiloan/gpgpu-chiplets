analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n}
reset -expression {!rst_gpgpu_n}
get_design_info
prove -property {wp_compute_fpv_top.P_DUP_FIRE_SLVERR}
report -results
report -trace wp_compute_fpv_top.P_DUP_FIRE_SLVERR -signals {wp_compute_fpv_top.s_axil_bvalid wp_compute_fpv_top.s_axil_bready wp_compute_fpv_top.s_axil_bresp wp_compute_fpv_top.u_dut.aw_addr_csr wp_compute_fpv_top.u_dut.gpu_busy_sync wp_compute_fpv_top.u_dut.db_req_vld wp_compute_fpv_top.u_dut.b_valid_csr wp_compute_fpv_top.u_dut.b_resp_csr wp_compute_fpv_top.ghost_first_fire_pending_q wp_compute_fpv_top.u_dut.aw_pend_csr wp_compute_fpv_top.u_dut.w_pend_csr}
exit
