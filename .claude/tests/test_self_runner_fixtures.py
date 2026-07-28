#!/home/s8/Babel/.venv/bin/python
"""Run the three self-runner harness fixtures as subprocesses and require rc==0.

Why this exists (HV-HARNESS-SWEEP-01):
  test_arch_h1_spine.py, test_rtl_mirror_typed_semantics.py and
  test_rtl_release_recovery.py are pre-pytest harness fixtures whose ``test_*``
  functions take arguments injected by their own ``main()`` (root/design/tmp), not
  pytest fixtures. They are excluded from function collection in conftest.py because
  pytest would report ``fixture 'root' not found`` — 18 false ERRORs.

  This module keeps them inside a plain ``pytest .claude/tests`` run by invoking each
  through its designed entrypoint and asserting a clean exit. Their internal guard
  counts (31 spine + 18 mirror + 5 release-recovery = 54) are printed on success, so a
  regression surfaces as a real FAIL here with the child's own output attached.

Non-vacuity: point SELF_RUNNERS at a file that exits non-zero and this test FAILS.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parent
VENV_PY = Path("/home/s8/Babel/.venv/bin/python")

SELF_RUNNERS = [
    "test_arch_h1_spine.py",
    "test_rtl_mirror_typed_semantics.py",
    "test_rtl_release_recovery.py",
]


def _run(name: str) -> tuple[int, str]:
    py = str(VENV_PY) if VENV_PY.is_file() else sys.executable
    p = subprocess.run([py, str(TESTS / name)], capture_output=True, text=True, timeout=600)
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def test_arch_h1_spine_self_runner() -> None:
    rc, out = _run("test_arch_h1_spine.py")
    assert rc == 0, f"test_arch_h1_spine.py exited {rc}\n{out[-4000:]}"


def test_rtl_mirror_typed_semantics_self_runner() -> None:
    rc, out = _run("test_rtl_mirror_typed_semantics.py")
    assert rc == 0, f"test_rtl_mirror_typed_semantics.py exited {rc}\n{out[-4000:]}"


def test_rtl_release_recovery_self_runner() -> None:
    rc, out = _run("test_rtl_release_recovery.py")
    assert rc == 0, f"test_rtl_release_recovery.py exited {rc}\n{out[-4000:]}"


if __name__ == "__main__":
    failures = 0
    for n in SELF_RUNNERS:
        rc, out = _run(n)
        tail = [ln for ln in out.strip().splitlines() if ln.strip()][-1:] or [""]
        print(f"{'PASS' if rc == 0 else 'FAIL'} {n} rc={rc} :: {tail[0][:90]}")
        failures += 1 if rc else 0
    if failures:
        print(f"{failures} self-runner fixture(s) FAILED")
        raise SystemExit(1)
    print(f"All {len(SELF_RUNNERS)} self-runner fixtures PASS")
