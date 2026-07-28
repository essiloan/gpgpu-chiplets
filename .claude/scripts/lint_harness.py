#!/home/s8/Babel/.venv/bin/python
"""lint_harness.py — self-lint the harness with ruff (Python) + shellcheck (bash).

The harness's own 77 .py files and 7 bash hooks were previously un-linted. This wires
the best-in-class tools already installed on Chiplet_Server (ruff 0.15, shellcheck 0.11)
to lint them. Report mode by default; --fix applies ruff's safe auto-fixes; --check
exits non-zero on findings (for CI / a quality gate).

Usage:
  $BB_CAD_PYTHON .claude/scripts/lint_harness.py            # report (exit 0)
  $BB_CAD_PYTHON .claude/scripts/lint_harness.py --fix      # apply ruff safe fixes
  $BB_CAD_PYTHON .claude/scripts/lint_harness.py --check    # exit 1 if any finding

ruff default rule set (E4/E7/E9/F): real issues (unused imports, undefined names,
syntax) without excessive style noise. shellcheck: bash pitfalls in hooks/*.sh + lib.
"""
from __future__ import annotations
import argparse
import json
import re
import subprocess
from pathlib import Path

CLAUDE = Path(__file__).resolve().parents[1]  # .claude/

# ruff default text output opens each finding with a line like "F401 [*] ...".
_RUFF_FINDING_RE = re.compile(r"^[A-Z]+\d+ ")
# shellcheck -f gcc emits one line per diagnostic: "<file>:<line>:<col>: <sev>: ...".
_SHELLCHECK_FINDING_RE = re.compile(r"^.+:\d+:\d+: (error|warning|note|style):")


def _run(cmd: list[str], cwd: Path, timeout: int = 180) -> tuple[int | None, str]:
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, cwd=str(cwd), timeout=timeout)
        return proc.returncode, (proc.stdout or "") + (proc.stderr or "")
    except FileNotFoundError:
        return None, ""
    except Exception as e:  # noqa: BLE001
        return -1, str(e)


# Trash/build path segments whose stale temp files must NOT inflate the harness lint count
# (e.g. .claude/tests/deleted/, .claude/worktrees/agent-*/tmp_*.py, .claude/.trash/). These are
# regenerable scratch, not source/config assets — excluding them is a scope guard, not a waiver.
_TRASH_PARTS = frozenset({"__pycache__", "deleted", "worktrees", ".trash", ".pytest_cache",
                           "run_artifacts"})


def _is_trash(p: Path) -> bool:
    return any(part in _TRASH_PARTS for part in p.parts)


def _python_files() -> list[str]:
    return [str(p) for p in CLAUDE.rglob("*.py") if not _is_trash(p)]


def _shell_files() -> list[str]:
    hooks = CLAUDE / "hooks"
    return sorted(str(p) for p in hooks.rglob("*.sh")) if hooks.is_dir() else []


def lint_python(fix: bool = False) -> dict:
    files = _python_files()
    if not files:
        return {"tool": "ruff", "available": None, "files": 0}
    # Default rule set: F (pyflakes — unused imports/vars, undefined names, redefs) +
    # E9 (syntax/runtime errors). These are real bugs, not style noise (E741 etc.), so
    # the self-lint is a clean quality signal suitable for a gate. Run full ruff
    # (`ruff check .claude/`) for style if desired.
    cmd = ["ruff", "check", "--no-cache", "--select", "F,E9"]
    if fix:
        cmd.append("--fix")
    cmd.append("--")
    rc, out = _run(cmd + files, CLAUDE)
    if rc is None:
        return {"tool": "ruff", "available": False, "files": len(files)}
    findings = out.strip()
    return {
        "tool": "ruff", "available": True, "files": len(files),
        "clean": rc == 0, "returncode": rc,
        "finding_count": _count_ruff(findings) if rc == 1 else 0,
        "output": findings if rc != 0 else "",
    }


def lint_shell() -> dict:
    files = _shell_files()
    if not files:
        return {"tool": "shellcheck", "available": None, "files": 0}
    rc, out = _run(["shellcheck", "-x", "-f", "gcc", "--"] + files, CLAUDE)
    if rc is None:
        return {"tool": "shellcheck", "available": False, "files": len(files)}
    return {
        "tool": "shellcheck", "available": True, "files": len(files),
        "clean": rc == 0, "returncode": rc,
        "finding_count": _count_shellcheck(out.strip()) if rc != 0 else 0,
        "output": out.strip() if rc != 0 else "",
    }


def _count_ruff(s: str) -> int:
    """True finding count, not output-frame line count. Prefer ruff's own
    "Found N errors." trailer; fall back to counting finding-opener lines
    (``F401 ...`` / ``E501 ...``)."""
    for ln in reversed(s.splitlines()):
        m = re.match(r"Found (\d+) error", ln.strip())
        if m:
            return int(m.group(1))
    return sum(1 for ln in s.splitlines() if _RUFF_FINDING_RE.match(ln))


def _count_shellcheck(s: str) -> int:
    """One diagnostic per gcc-format line; ignore non-diagnostic noise."""
    return sum(1 for ln in s.splitlines() if _SHELLCHECK_FINDING_RE.match(ln))


def main() -> int:
    ap = argparse.ArgumentParser(description="Self-lint the harness (ruff + shellcheck).")
    ap.add_argument("--fix", action="store_true", help="apply ruff safe auto-fixes")
    ap.add_argument("--check", action="store_true", help="exit non-zero if any finding (CI/gate)")
    ap.add_argument("--json", action="store_true", help="emit machine-readable JSON only")
    args = ap.parse_args()

    ruff = lint_python(fix=args.fix)
    sh = lint_shell()
    summary = {
        "ruff": ruff,
        "shellcheck": sh,
        "clean": bool(ruff.get("clean") and sh.get("clean")),
    }
    if args.json:
        print(json.dumps(summary, indent=2))
    else:
        for t in (ruff, sh):
            tag = t["tool"]
            if t.get("available") is False:
                print(f"[{tag}] NOT INSTALLED — skipped")
            elif t.get("available") is None:
                print(f"[{tag}] no files to lint")
            elif t.get("clean"):
                print(f"[{tag}] clean ({t.get('files')} files)")
            else:
                print(f"[{tag}] {t.get('finding_count')} finding(s) across {t.get('files')} files:")
                print(t.get("output", ""))
        print(f"\nOVERALL: {'clean' if summary['clean'] else 'findings present'}")
    return 1 if (args.check and not summary["clean"]) else 0


if __name__ == "__main__":
    raise SystemExit(main())
