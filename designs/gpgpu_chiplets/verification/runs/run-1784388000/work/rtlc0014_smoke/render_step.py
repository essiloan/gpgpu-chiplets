import sys
sys.path.insert(0, '.claude/skills/bb-invoke-verilator/scripts')
import render_verilator_sh as r
sys.argv = ['render_verilator_sh.py',
            '--file-list', 'designs/gpgpu_chiplets/rtl/file_list.f',
            '--tb-cpp', 'designs/gpgpu_chiplets/rtl/dram/tb/tb_dram_rtlc0013_id_chain.cpp',
            '--top-module', 'dram_stack_controller',
            '--out-dir', 'designs/gpgpu_chiplets/verification/runs/run-1784388000/work/rtlc0014_smoke',
            '--stamp', 'c14_smoke']
rc = r.main()
sys.exit(rc)
