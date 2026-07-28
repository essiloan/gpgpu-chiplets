import sys, os
sys.path.insert(0, '.claude/skills/bb-invoke-verilator/scripts')
import run_verilator as r
os.environ['BB_CAD_TIMEOUT_BB_INVOKE_VERILATOR'] = '600'
sys.argv = ['run_verilator.py',
            '--script', 'designs/gpgpu_chiplets/verification/runs/run-1784388000/work/rtlc0014_smoke/run_verilator_c14_smoke.sh',
            '--log', 'designs/gpgpu_chiplets/verification/runs/run-1784388000/work/rtlc0014_smoke/build_smoke.log',
            '--stamp', 'c14_smoke']
rc = r.main()
sys.exit(rc)
