# JasperGold Superlint - STRUCTURAL gate mode
# Target: dram_stack_controller.sv (candidate-touched file)
# Scope: structural lint only; no formal proofs.

# Analyze all dram files (so peer modules resolve)
analyze -sv [glob /home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/*.sv]

# Elaborate target top
elaborate -top dram_stack_controller

# Clock/reset setup (DRAM is single-domain clk_mem per design)
clock clk_mem
reset -expr {!(rst_mem_n)}

# Superlint structural extraction
check_superlint -init
check_superlint -extract
check_superlint -report -violation -property -csv -file /home/s8/Babel/designs/gpgpu_chiplets/rtl/static/RTL-C-0015/evidence/superlint.csv -detailed

exit -force
