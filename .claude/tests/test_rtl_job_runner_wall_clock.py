#!/home/s8/Babel/.venv/bin/python
"""O5 (HV-HARNESS-SWEEP-01): wall-clock watchdog in rtl_job_runner.py.

A JasperGold run whose `set_per_property_time_limit` is advisory cannot be trusted to
self-bound — properties have been observed running 12x the limit. The runner MUST offer
an external wall-clock kill (process-group + SIGTERM/SIGKILL) that returns a typed
timeout/undetermined status and NEVER pass/PROVEN.

Mutation check: revert the watchdog (drop the start_new_session + killpg path, or change
the runner_status on timed_out from "fail" to "pass") → test_wall_clock_kills_sleep fails.
"""
from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".claude" / "scripts"))

from rtl_job_runner import run_job  # noqa: E402


def _make_cfg(tmp_path: Path, command, *, enforce_wall_clock: bool, timeout_s: int,
              shell: bool = False) -> Path:
    cfg = {
        "job_id": "wd_test",
        "command": command,
        "shell": shell,
        "cwd": str(tmp_path),
        "timeout_s": timeout_s,
        "declared_typed_status": "unknown",
        "log_dir": str(tmp_path / "logs"),
        "enforce_wall_clock": enforce_wall_clock,
    }
    p = tmp_path / "cfg.json"
    p.write_text(json.dumps(cfg))
    return p


def test_wall_clock_kills_sleep(tmp_path: Path) -> None:
    """The watchdog MUST kill a `sleep 60` well before 60s when timeout_s=2.
    The envelope MUST be runner_status=fail + timed_out=true + timeout_reason=WALL_CLOCK_KILLED,
    and the declared_typed_status is preserved (never reinterpreted to PROVEN)."""
    # bash /bin/sleep so start_new_session works regardless of platform sleep binary
    cfg = _make_cfg(tmp_path, "sleep 60", enforce_wall_clock=True, timeout_s=2, shell=True)
    result = run_job(cfg)
    assert result["runner_status"] == "fail", f"expected fail, got {result['runner_status']}"
    assert result["timed_out"] is True, f"expected timed_out=True, got {result}"
    assert result["timeout_reason"] == "WALL_CLOCK_KILLED", \
        f"expected WALL_CLOCK_KILLED, got {result.get('timeout_reason')}"
    assert result["enforce_wall_clock"] is True
    # declared_typed_status is preserved verbatim, NOT promoted to pass/proven on timeout
    assert result["declared_typed_status"] == "unknown"
    # the watchdog actually killed something long before 60s
    assert result["duration_s"] < 30, \
        f"watchdog did not bound the run: duration={result['duration_s']}"
    # a terminating signal was recorded (name string)
    assert result["terminating_signal"] in ("SIGTERM", "SIGKILL"), \
        f"expected SIGTERM/SIGKILL, got {result.get('terminating_signal')}"


def test_no_wall_clock_default_uses_subprocess_run_timeout(tmp_path: Path) -> None:
    """Without enforce_wall_clock, the runner keeps its legacy subprocess.run(timeout=...)
    behavior — the immediate child is killed (no group kill), timeout_reason stays None.
    This proves the watchdog is OPT-IN and does not change non-jg runs."""
    cfg = _make_cfg(tmp_path, "sleep 60", enforce_wall_clock=False, timeout_s=1, shell=True)
    result = run_job(cfg)
    assert result["runner_status"] == "fail"
    assert result["timed_out"] is True
    assert result["timeout_reason"] is None, \
        f"legacy path must not set WALL_CLOCK_KILLED; got {result['timeout_reason']}"
    assert result["enforce_wall_clock"] is False


def test_fast_command_passes_under_watchdog(tmp_path: Path) -> None:
    """A short command that exits 0 before the wall-clock budget still passes —
    the watchdog is benign when the run is fast."""
    cfg = _make_cfg(tmp_path, "true", enforce_wall_clock=True, timeout_s=10, shell=True)
    result = run_job(cfg)
    assert result["runner_status"] == "pass", f"expected pass, got {result}"
    assert result["timed_out"] is False
    assert result["timeout_reason"] is None


def test_mutation_revert_breaks_kill(tmp_path: Path) -> None:
    """Mutation: if enforce_wall_clock were wired wrong (e.g. forgot start_new_session so
    the kill only hits the immediate shell child), the sleep grandchild would keep running
    past the timeout. We assert the duration is bounded by the watchdog budget + grace."""
    cfg = _make_cfg(tmp_path, "sleep 30", enforce_wall_clock=True, timeout_s=2, shell=True)
    result = run_job(cfg)
    # If the watchdog regresses, this duration will approach 30s (the sleep ran to completion).
    assert result["duration_s"] < 10, \
        f"watchdog regression: sleep ran {result['duration_s']}s (expected killed ~2-7s)"


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("test", nargs="?", help="run a single test by name")
    a = ap.parse_args()
    fns = [(n, fn) for n, fn in sorted(globals().items())
           if n.startswith("test_") and callable(fn)]
    if a.list:
        for n, _ in fns:
            print(n)
        raise SystemExit(0)
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        # Look the single-test function up by name; `fn` from the comprehension above
        # does NOT leak into this scope (Python 3 comprehension scoping) — referencing it
        # here raised NameError on every `--test <name>` invocation.
        target = [(a.test, globals()[a.test])] if a.test else fns
        failures = 0
        for name, fn in target:
            # each test gets its own fresh subdir
            sub = td / name
            sub.mkdir()
            try:
                fn(sub)
                print(f"PASS {name}")
            except Exception as e:
                print(f"FAIL {name}: {type(e).__name__}: {e}")
                failures += 1
        if failures:
            print(f"{failures} test(s) FAILED")
            raise SystemExit(1)
        print(f"All {len(target)} rtl_job_runner wall-clock tests PASS")
