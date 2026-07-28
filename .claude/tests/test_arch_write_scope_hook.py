#!/home/s8/Babel/.venv/bin/python
"""Regression suite for bb-hook-architect-write-scope.sh (harness round HV-ARCH-HOOK-01).

Root cause fixed: the hook invoked architecture_workgraph.py by a RELATIVE path with `--root .`,
both CWD-dependent. Run with CWD=designs/<d>/ it looked for designs/<d>/.claude/scripts/... and
hard-blocked every architecture write (the Phase-1 false block). The fix resolves the harness root
via project_root()/hook-location, invokes the script by ABSOLUTE path, passes --root explicitly,
and never falls back to a project-local .claude tree.

Each test drives the REAL hook script against a hermetic temp repo (its own .claude with a copied
architecture_workgraph.py + lib/common.sh) so enforcement is exercised end-to-end from BOTH the
repo-root CWD and the design-dir CWD.

Run: $BB_CAD_PYTHON .claude/tests/test_arch_write_scope_hook.py
Exit 0 = all guards fire as expected.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path("/home/s8/Babel")
HOOK_SRC = REPO / ".claude" / "hooks" / "bb-hook-architect-write-scope.sh"
COMMON_SRC = REPO / ".claude" / "hooks" / "lib" / "common.sh"
WG_SRC = REPO / ".claude" / "scripts" / "architecture_workgraph.py"
STATE_SRC = REPO / ".claude" / "scripts" / "architecture_state.py"
VENV_PY = REPO / ".venv" / "bin" / "python"

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _make_repo(tmp: Path, *, with_wg: bool = True, init_flow: bool = True) -> Path:
    """Build a hermetic repo: <tmp>/.claude/{hooks,scripts}, a git tree, and (optionally) an
    initialized architecture_flow_state.json so enforcement is LIVE (not shadow-mode)."""
    root = tmp / "repo"
    (root / ".claude" / "hooks" / "lib").mkdir(parents=True)
    (root / ".claude" / "scripts").mkdir(parents=True)
    shutil.copy(HOOK_SRC, root / ".claude" / "hooks" / HOOK_SRC.name)
    shutil.copy(COMMON_SRC, root / ".claude" / "hooks" / "lib" / "common.sh")
    if with_wg:
        shutil.copy(WG_SRC, root / ".claude" / "scripts" / WG_SRC.name)
        # architecture_workgraph imports nothing project-local for check-write, but copy state too
        # so a future dependency does not silently break the fixture.
        if STATE_SRC.is_file():
            shutil.copy(STATE_SRC, root / ".claude" / "scripts" / STATE_SRC.name)
    # a .venv symlink so cad_python resolves inside the fixture (fallback to real venv)
    (root / ".venv" / "bin").mkdir(parents=True)
    try:
        (root / ".venv" / "bin" / "python").symlink_to(VENV_PY)
    except OSError:
        pass
    design_arch = root / "designs" / "fixturedesign" / "architecture"
    design_arch.mkdir(parents=True)
    if init_flow:
        # minimal live flow-state → check_write leaves shadow-mode and enforces.
        (design_arch / "architecture_flow_state.json").write_text(json.dumps({
            "schema_version": "1.0", "design_name": "fixturedesign", "status": "NEW",
        }))
    return root


def _run_hook(root: Path, cwd: Path, target: str, *, project_dir: str | None = "root") -> int:
    return _run_hook_full(root, cwd, target, project_dir=project_dir)[0]


def _run_hook_full(root: Path, cwd: Path, target: str, *, project_dir: str | None = "root"):
    hook = root / ".claude" / "hooks" / HOOK_SRC.name
    env = dict(os.environ)
    env["BB_CAD_PYTHON"] = str(VENV_PY)
    if project_dir == "root":
        env["CLAUDE_PROJECT_DIR"] = str(root)
    elif project_dir is None:
        env.pop("CLAUDE_PROJECT_DIR", None)
    else:
        env["CLAUDE_PROJECT_DIR"] = project_dir
    stdin = json.dumps({"tool_input": {"file_path": target}})
    p = subprocess.run(["bash", str(hook)], input=stdin, cwd=str(cwd),
                       capture_output=True, text=True, env=env)
    return p.returncode, p.stderr


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        root = _make_repo(tmp)
        dz = "designs/fixturedesign"
        rpt = str(root / dz / "architecture" / "reports" / "phase1.json")
        evd = str(root / dz / "architecture" / "evidence" / "x.json")
        mas = str(root / dz / "mas" / "mas.json")
        prd = str(root / dz / "PRD.md")
        aspec = str(root / dz / "arch_spec" / "s.json")
        spine = str(root / dz / "architecture" / "candidates" / "ARCH-C-0001" / "manifest.json")
        ungr = str(root / dz / "architecture" / "misc" / "x.json")

        # ── invocation from BOTH CWDs on an allowed worker path ──
        for label, cwd in [("repo_cwd", root), ("design_cwd", root / dz)]:
            rc = _run_hook(root, cwd, rpt)
            _check(f"P.report_writable.{label}", rc == 0, f"exit={rc}")
        _check("P.evidence_writable.design_cwd",
               _run_hook(root, root / dz, evd) == 0)

        # ── the exact Phase-1 regression: design-dir CWD must NOT false-block ──
        _check("REGRESSION.design_cwd_no_false_block",
               _run_hook(root, root / dz, rpt) == 0,
               "design-dir CWD blocked a worker report (the bug)")

        # ── forbidden canonical compat paths (from design CWD) must BLOCK (exit 2) ──
        _check("N.mas_blocked", _run_hook(root, root / dz, mas) == 2)
        _check("N.prd_blocked", _run_hook(root, root / dz, prd) == 2)
        _check("N.arch_spec_blocked", _run_hook(root, root / dz, aspec) == 2)

        # ── forbidden script-owned spine artifact must BLOCK ──
        _check("N.spine_candidate_blocked", _run_hook(root, root / dz, spine) == 2)

        # ── ungranted path under architecture/ must BLOCK ──
        _check("N.ungranted_arch_path_blocked", _run_hook(root, root / dz, ungr) == 2)

        # ── path traversal: a target that escapes reports/ via .. back into the design's mas/
        #    must normalize to designs/<d>/mas/... and BLOCK. From architecture/reports/, `../../`
        #    lands at the design root, then mas/mas.json (a canonical compat path). ──
        trav = str(root / dz / "architecture" / "reports" / ".." / ".." / "mas" / "mas.json")
        rc_trav = _run_hook(root, root / dz, trav)
        _check("N.path_traversal_to_mas_blocked", rc_trav == 2,
               f"traversal into mas/ must block, exit={rc_trav}")

        # ── path traversal escaping the design entirely (up to repo root) is a clean no-op:
        #    it is not a governed design path, so the hook must NOT block (exit 0), and must not
        #    crash. Proves normalization does not mis-attribute an out-of-design path. ──
        trav_esc = str(root / dz / "architecture" / "reports" / ".." / ".." / ".." / ".." / "mas" / "mas.json")
        _check("N.path_traversal_escape_noop", _run_hook(root, root / dz, trav_esc) == 0,
               "traversal escaping all designs/ must be a clean no-op")

        # ── invalid design slug: hook regex rejects → exits 0 (not this hook's concern) ──
        badslug = str(root / "designs" / "BAD SLUG!!" / "architecture" / "reports" / "x.json")
        _check("N.invalid_design_slug_noop", _run_hook(root, root / dz, badslug) == 0,
               "invalid slug should be a clean no-op (exit 0), not a crash")

        # ── absent harness script: hook must FAIL CLOSED (exit 2) via the EXPLICIT guard, never
        #    fall back. Assert the specific diagnostic so this proves the dedicated guard ran
        #    (not merely the downstream invocation failing on a missing file). ──
        root_nowg = _make_repo(tmp / "nowg", with_wg=False)
        rc_nowg, err_nowg = _run_hook_full(root_nowg, root_nowg / dz,
                            str(root_nowg / dz / "architecture" / "reports" / "x.json"))
        _check("N.absent_harness_script_fails_closed",
               rc_nowg == 2 and "authority script not found" in err_nowg,
               f"exit={rc_nowg} err={err_nowg[:120]!r}")

        # ── no project-local .claude fallback: plant a POISONED designs/<d>/.claude that would
        #    (under the old bug) be used from the design CWD. The fix must ignore it and use the
        #    harness-root script — proven by a normally-allowed report path returning 0, and by
        #    the poisoned script NEVER executing (it would `exit 2` unconditionally). ──
        poison_dir = root / dz / ".claude" / "scripts"
        poison_dir.mkdir(parents=True, exist_ok=True)
        (poison_dir / "architecture_workgraph.py").write_text(
            "import sys\nsys.stderr.write('POISON-LOCAL-CLAUDE-EXECUTED')\nsys.exit(2)\n")
        rc_poison = _run_hook(root, root / dz, rpt)
        _check("N.no_project_local_claude_fallback", rc_poison == 0,
               f"design-local .claude poison must be ignored; exit={rc_poison}")

        # ── failed workgraph authority: make the copied script return non-zero → hook blocks.
        #    Simulate by pointing the flow-state present + a target the authority refuses is already
        #    covered by N.ungranted; here assert the *authority exit code* propagates (a broken
        #    script that errors must block, not silently pass). ──
        root_brk = _make_repo(tmp / "brk", with_wg=True)
        (root_brk / ".claude" / "scripts" / "architecture_workgraph.py").write_text(
            "import sys\nsys.exit(3)\n")  # authority errors
        rc_brk = _run_hook(root_brk, root_brk / dz,
                           str(root_brk / dz / "architecture" / "reports" / "x.json"))
        _check("N.failed_workgraph_authority_blocks", rc_brk == 2, f"exit={rc_brk}")

        # ── no CLAUDE_PROJECT_DIR set: must resolve via git toplevel / hook location, still work ──
        subprocess.run(["git", "init", "-q"], cwd=str(root), capture_output=True)
        _check("P.no_project_dir_env_resolves",
               _run_hook(root, root / dz, rpt, project_dir=None) == 0,
               "must resolve root without CLAUDE_PROJECT_DIR (git toplevel / hook location)")

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} arch-write-scope-hook guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
