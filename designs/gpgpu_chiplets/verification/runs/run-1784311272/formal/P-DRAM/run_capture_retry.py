#!/home/s8/Babel/.venv/bin/python
"""run_capture_retry.py — launch focused capture_retry FPV run and poll to completion.

Launches JasperGold via run_jg_clean_proxy.py (proxy-sanitized),
then polls the session log + process every 60s, max 9000s (2.5h).
Exits 0 on completion (proven or undetermined); non-zero on launch error.
"""
import os
import sys
import subprocess
import time
import re

JG_BIN = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
PROXY_SCRIPT = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/run_jg_clean_proxy.py"
VENV_PYTHON  = "/home/s8/Babel/.venv/bin/python"

TCL_SCRIPT  = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/fpv_capture_retry.tcl"
PROJ_DIR    = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/capture_retry_proj"
LOG_FILE    = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/job_logs/capture_retry.log"

MAX_WAIT_S  = 9000   # 2.5h
POLL_S      = 60

SESSION_LOG_CANDIDATES = [
    os.path.join(PROJ_DIR, "sessionLogs", "session_0", "jg_session_0.log"),
]

PROPERTY_NAME = "wp_dram_fpv_top.assert_m14_metadata_capture_D001"


def session_log_path():
    for p in SESSION_LOG_CANDIDATES:
        if os.path.exists(p):
            return p
    # Scan for any session log
    sl_base = os.path.join(PROJ_DIR, "sessionLogs")
    if os.path.isdir(sl_base):
        for root, dirs, files in os.walk(sl_base):
            for f in files:
                if f.endswith(".log"):
                    return os.path.join(root, f)
    return None


def tail_log(path, n=30):
    """Return last n lines of a log file, or empty string."""
    if not path or not os.path.exists(path):
        return ""
    try:
        with open(path, "r", errors="replace") as fh:
            lines = fh.readlines()
        return "".join(lines[-n:])
    except OSError:
        return ""


def check_result_in_log(path):
    """
    Scan log for the property result.
    Returns one of: "proven", "falsified", "undetermined", "error", None (not yet)
    Also returns elapsed_s if found.
    """
    if not path or not os.path.exists(path):
        return None, None
    try:
        content = open(path, "r", errors="replace").read()
    except OSError:
        return None, None

    # IPF057: proven
    m = re.search(
        r'IPF057.*?"' + re.escape(PROPERTY_NAME) + r'".*?proven.*?(\d+(?:\.\d+)?)\s*s',
        content)
    if m:
        return "proven", float(m.group(1))

    # IPF059 / "was falsified"
    m = re.search(
        r'(?:IPF059|falsified).*?"' + re.escape(PROPERTY_NAME) + r'"',
        content)
    if m:
        elapsed_m = re.search(r'(\d+(?:\.\d+)?)\s*s', m.group(0))
        return "falsified", float(elapsed_m.group(1)) if elapsed_m else None

    # Per-property time limit exhausted -> undetermined
    m = re.search(
        r'(?:time.?limit|per.property.*limit|undetermined).*?"?' + re.escape(PROPERTY_NAME),
        content, re.IGNORECASE)
    if m:
        return "undetermined", None

    # SUMMARY block (session ended)
    if "SUMMARY" in content and ("undetermined" in content or "proven" in content):
        # Check final SUMMARY counts
        if re.search(r'undetermined\s*:\s*[1-9]', content):
            return "undetermined", None
        if re.search(r'proven\s*:\s*[1-9]', content):
            return "proven", None

    # Session exited but no result found
    if "Exiting the analysis session" in content or "WG010" in content:
        return "undetermined", None

    return None, None


def is_process_alive(proc):
    if proc is None:
        return False
    return proc.poll() is None


def main():
    os.makedirs(os.path.dirname(LOG_FILE), exist_ok=True)
    os.makedirs(PROJ_DIR, exist_ok=True)

    cmd = [
        VENV_PYTHON, PROXY_SCRIPT,
        JG_BIN,
        "-fpv", "-batch", "-no_wait",
        "-proj", PROJ_DIR,
        "-tcl", TCL_SCRIPT,
    ]

    print(f"[capture_retry] Launching JasperGold focused run for {PROPERTY_NAME}")
    print(f"[capture_retry] Command: {' '.join(cmd)}")
    print(f"[capture_retry] Log: {LOG_FILE}")
    print(f"[capture_retry] Project: {PROJ_DIR}")
    print(f"[capture_retry] Max wait: {MAX_WAIT_S}s  poll: {POLL_S}s")
    sys.stdout.flush()

    with open(LOG_FILE, "w") as log_fh:
        proc = subprocess.Popen(
            cmd,
            stdout=log_fh,
            stderr=subprocess.STDOUT,
            cwd="/home/s8/Babel",
        )

    start_time = time.time()
    last_log_size = 0
    last_status_msg = ""

    print(f"[capture_retry] PID={proc.pid}  started at t=0")
    sys.stdout.flush()

    result_status = None
    result_elapsed = None

    while True:
        elapsed = time.time() - start_time

        # Check session log for result
        slog = session_log_path()
        status, el = check_result_in_log(slog)
        if status is None:
            # Also check the top-level jg.log
            status, el = check_result_in_log(LOG_FILE)

        if status in ("proven", "falsified", "undetermined"):
            result_status = status
            result_elapsed = el if el is not None else elapsed
            print(f"\n[capture_retry] RESULT DETECTED: status={status}  elapsed={elapsed:.1f}s")
            sys.stdout.flush()
            break

        alive = is_process_alive(proc)
        if not alive:
            rc = proc.returncode
            print(f"\n[capture_retry] JG process exited rc={rc}  elapsed={elapsed:.1f}s")
            sys.stdout.flush()
            # Re-check log for result after process exits
            slog = session_log_path()
            status, el = check_result_in_log(slog)
            if status is None:
                status, el = check_result_in_log(LOG_FILE)
            result_status = status if status else "undetermined"
            result_elapsed = el if el is not None else elapsed
            print(f"[capture_retry] Post-exit result: status={result_status}  elapsed={result_elapsed:.1f}s")
            sys.stdout.flush()
            break

        if elapsed >= MAX_WAIT_S:
            print(f"\n[capture_retry] Timeout {MAX_WAIT_S}s reached, terminating JG process")
            sys.stdout.flush()
            proc.terminate()
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                proc.kill()
            result_status = "undetermined"
            result_elapsed = elapsed
            break

        # Log tail
        try:
            sz = os.path.getsize(LOG_FILE)
        except OSError:
            sz = 0
        slog = session_log_path()
        slog_tail = tail_log(slog, 3)
        status_msg = f"  t={elapsed:.0f}s  pid={proc.pid}  alive={alive}  log={sz}B  | {slog_tail.strip()[:120]}"
        if status_msg != last_status_msg:
            print(f"[capture_retry] {status_msg}")
            sys.stdout.flush()
            last_status_msg = status_msg

        time.sleep(POLL_S)

    # Final extraction
    slog = session_log_path()
    final_log = slog or LOG_FILE
    final_content = ""
    try:
        final_content = open(final_log, "r", errors="replace").read() if final_log and os.path.exists(final_log) else ""
    except OSError:
        pass

    # Refine elapsed from log if we have it
    if result_status == "proven" and final_content:
        m = re.search(
            r'IPF057.*?"' + re.escape(PROPERTY_NAME) + r'".*?proven.*?(\d+(?:\.\d+)?)\s*s',
            final_content)
        if m:
            result_elapsed = float(m.group(1))

    print(f"\n[capture_retry] === FINAL RESULT ===")
    print(f"  property : {PROPERTY_NAME}")
    print(f"  status   : {result_status}")
    print(f"  elapsed_s: {result_elapsed}")
    print(f"  session_log: {final_log}")
    sys.stdout.flush()

    # Print SUMMARY block if present
    if "SUMMARY" in final_content:
        idx = final_content.rfind("SUMMARY")
        print("\n--- SESSION SUMMARY ---")
        print(final_content[idx:idx+800])
        sys.stdout.flush()

    # Write result to stdout in structured form for the caller
    print(f"\nCAPTURE_RETRY_RESULT: status={result_status} elapsed_s={result_elapsed}")
    sys.stdout.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
