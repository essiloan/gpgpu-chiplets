#!/home/s8/Babel/.venv/bin/python
"""Poll the two JasperGold processes and show current log status."""
import subprocess
import re
from pathlib import Path

MAIN_LOG = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/jg_proj/sessionLogs/session_0/jg_session_0.log")
MUT_LOG  = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/jg_proj/sessionLogs/session_0/jg_session_0.log")
MAIN_PID = 3411077
MUT_PID  = 3396014

def pid_alive(pid):
    try:
        r = subprocess.run(["ps", "-p", str(pid)], capture_output=True)
        return r.returncode == 0
    except Exception:
        return False

def tail_log(path, n=25):
    try:
        text = path.read_text(errors="replace")
        lines = text.splitlines()
        return "\n".join(lines[-n:])
    except Exception as e:
        return f"(error reading: {e})"

def check_proven(path):
    try:
        text = path.read_text(errors="replace").lower()
        has_prove = "prove -all" in text
        has_result = bool(re.search(r"\b(proven|falsified|covered|cex|undetermined|bounded|vacuous)\b", text))
        has_done = bool(re.search(r"(jasper.*done|exit:0|prove complete|result:)", text))
        return has_prove, has_result, has_done
    except Exception:
        return False, False, False

print("=== MAIN JG (P-DRAM) pid=%d alive=%s ===" % (MAIN_PID, pid_alive(MAIN_PID)))
hp, hr, hd = check_proven(MAIN_LOG)
print(f"  has prove -all: {hp}, has result lines: {hr}, has done marker: {hd}")
print(f"  log lines: {len(MAIN_LOG.read_text(errors='replace').splitlines())}")
print(tail_log(MAIN_LOG, 20))

print()
print("=== MUTATION JG pid=%d alive=%s ===" % (MUT_PID, pid_alive(MUT_PID)))
hp, hr, hd = check_proven(MUT_LOG)
print(f"  has prove -all: {hp}, has result lines: {hr}, has done marker: {hd}")
print(f"  log lines: {len(MUT_LOG.read_text(errors='replace').splitlines())}")
print(tail_log(MUT_LOG, 20))
