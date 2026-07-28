# ASAP7 MMMC view template for cadence_harness / Innovus integrated timing.
# Source after .claude/scripts/cadence_env.sh has populated ASAP7 variables.

set SC $env(SC7P5T_28)

create_library_set -name ls_ss -timing [glob $SC/LIB/NLDM/*SS*.lib]
create_library_set -name ls_tt -timing [glob $SC/LIB/NLDM/*TT*.lib]
create_library_set -name ls_ff -timing [glob $SC/LIB/NLDM/*FF*.lib]

create_rc_corner -name rc_ss -qx_tech_file $env(BB_ASAP7_QRC_SS)
create_rc_corner -name rc_tt -qx_tech_file $env(BB_ASAP7_QRC_TT)
create_rc_corner -name rc_ff -qx_tech_file $env(BB_ASAP7_QRC_FF)

create_delay_corner -name dc_ss -library_set ls_ss -rc_corner rc_ss
create_delay_corner -name dc_tt -library_set ls_tt -rc_corner rc_tt
create_delay_corner -name dc_ff -library_set ls_ff -rc_corner rc_ff

# Constraint modes should be design-specific and source constraints/<design>.sdc.
# Example:
# create_constraint_mode -name func -sdc_files [list constraints/$env(DESIGN_NAME).sdc]
# create_analysis_view -name func_ss -constraint_mode func -delay_corner dc_ss
# create_analysis_view -name func_tt -constraint_mode func -delay_corner dc_tt
# create_analysis_view -name func_ff -constraint_mode func -delay_corner dc_ff
# set_analysis_view -setup [list func_ss func_tt] -hold [list func_ff]
