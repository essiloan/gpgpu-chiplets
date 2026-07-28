#!/home/s8/Babel/.venv/bin/python
"""Hermetic test for bb-hook-rtl-write-scope.sh + bb-hook-verif-write-scope.sh (O1 fix).

Proves the HV-ARCH-HOOK-01 sibling fix: the hooks resolve the harness root + ownership authority
script + manifest by ABSOLUTE path (project_root()/hook-location) and `--base "$ROOT/..."`, so they
do NOT false-block when invoked from a design-CWD (the prior relative-path bug hard-blocked every
RTL/verif write from CWD=designs/<d>/). Also verifies the frozen rtl/gpgpu/** hard-deny and the
manifest fail-closed (ungranted path) still hold from any CWD.

Run: $BB_CAD_PYTHON .claude/tests/test_rtl_verif_write_scope_hook.py
"""
from __future__ import annotations
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HOOKS = REPO / ".claude" / "hooks"
SCRIPTS = REPO / ".claude" / "scripts"
RTL_HOOK = HOOKS / "bb-hook-rtl-write-scope.sh"
VERIF_HOOK = HOOKS / "bb-hook-verif-write-scope.sh"
COMMON = HOOKS / "lib" / "common.sh"
RTL_OWN = SCRIPTS / "rtl_ownership.py"
OWN_SCHEMA = REPO / ".claude" / "schemas" / "rtl_ownership_manifest.schema.json"
VENV_PY = REPO / ".venv" / "bin" / "python"

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _make_repo(tmp: Path, *, manifest: dict | None) -> Path:
    root = tmp / "repo"
    (root / ".claude" / "hooks" / "lib").mkdir(parents=True)
    (root / ".claude" / "scripts").mkdir(parents=True)
    (root / ".claude" / "schemas").mkdir(parents=True)
    shutil.copy(RTL_HOOK, root / ".claude" / "hooks" / RTL_HOOK.name)
    shutil.copy(VERIF_HOOK, root / ".claude" / "hooks" / VERIF_HOOK.name)
    shutil.copy(COMMON, root / ".claude" / "hooks" / "lib" / "common.sh")
    shutil.copy(RTL_OWN, root / ".claude" / "scripts" / RTL_OWN.name)
    shutil.copy(OWN_SCHEMA, root / ".claude" / "schemas" / OWN_SCHEMA.name)
    # cad_python() looks for $BB_CAD_PYTHON then .venv/bin/python; provide the latter.
    (root / ".venv" / "bin").mkdir(parents=True)
    try:
        (root / ".venv" / "bin" / "python").symlink_to(VENV_PY)
    except OSError:
        pass
    dz = root / "designs" / "fixturedesign"
    (dz / "rtl" / "ctrl").mkdir(parents=True)
    (dz / "rtl" / "gpgpu" / "top").mkdir(parents=True)
    (dz / "rtl" / "misc").mkdir(parents=True)
    (dz / "verification" / "runs" / "x").mkdir(parents=True)
    for f in ["rtl/ctrl/owner_authed.sv", "rtl/gpgpu/top/frozen.sv", "rtl/misc/ungranted.sv"]:
        (dz / f).write_text("// fixture\n")
    if manifest is not None:
        (dz / "rtl" / "rtl_ownership_manifest.json").write_text(json.dumps(manifest))
    # git-init so project_root()'s git-toplevel fallback resolves (no CLAUDE_PROJECT_DIR case).
    subprocess.run(["git", "init", "-q"], cwd=str(root), check=False)
    return root


def _run(hook_name: str, root: Path, cwd: Path, target: str, *, project_dir: str | None) -> int:
    hook = root / ".claude" / "hooks" / hook_name
    env = dict(os.environ)
    env["BB_CAD_PYTHON"] = str(VENV_PY)
    if project_dir is None:
        env.pop("CLAUDE_PROJECT_DIR", None)
    else:
        env["CLAUDE_PROJECT_DIR"] = project_dir
    stdin = json.dumps({"tool_input": {"file_path": target}})
    p = subprocess.run(["bash", str(hook)], input=stdin, cwd=str(cwd),
                       capture_output=True, text=True, env=env)
    return p.returncode


# Minimal schema-valid ownership manifest granting authorized-write to rtl/ctrl/**.
_MANIFEST = {
    "schema_version": "1.0", "manifest_id": "om-fixture", "design_name": "fixturedesign",
    "source_sets": [
        {"set_id": "ctrl_pkg", "name": "ctrl pkg", "path_glob": "rtl/ctrl/**",
         "permission": "authorized-write", "owner_role": "bba-rtl-implementer"},
        {"set_id": "frozen", "name": "frozen", "path_glob": "rtl/gpgpu/**",
         "permission": "read-only-exact-digest", "owner_role": "frozen"},
    ],
}


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = _make_repo(Path(td), manifest=_MANIFEST)
        dz = "designs/fixturedesign"
        authed = str(root / dz / "rtl" / "ctrl" / "owner_authed.sv")
        frozen = str(root / dz / "rtl" / "gpgpu" / "top" / "frozen.sv")
        ungranted = str(root / dz / "rtl" / "misc" / "ungranted.sv")

        # ── O1 core: an AUTHORIZED path is allowed from BOTH repo-root AND design-dir CWD ──
        rc_root = _run("bb-hook-rtl-write-scope.sh", root, root, authed, project_dir=str(root))
        rc_designdir = _run("bb-hook-rtl-write-scope.sh", root, root / dz, authed, project_dir=str(root))
        _check("rtl.authorized_allowed_from_repo_root", rc_root == 0,
               f"rc={rc_root} (must be 0=allow)")
        _check("rtl.authorized_allowed_from_design_cwd_O1", rc_designdir == 0,
               f"rc={rc_designdir} (O1: must NOT false-block from design CWD; was exit 2 before fix)")

        # ── frozen rtl/gpgpu/** is hard-denied from design CWD (regression guard) ──
        rc_frozen = _run("bb-hook-rtl-write-scope.sh", root, root / dz, frozen, project_dir=str(root))
        _check("rtl.frozen_gpgpu_blocked_from_design_cwd", rc_frozen == 2,
               f"rc={rc_frozen} (must be 2=blocked)")

        # ── fail-closed: ungranted path blocked from design CWD (manifest authority intact) ──
        rc_ungranted = _run("bb-hook-rtl-write-scope.sh", root, root / dz, ungranted, project_dir=str(root))
        _check("rtl.ungranted_blocked_from_design_cwd", rc_ungranted == 2,
               f"rc={rc_ungranted} (fail-closed: no source set matches)")

        # ── no CLAUDE_PROJECT_DIR: project_root falls back to git toplevel / hook location ──
        rc_nocpd = _run("bb-hook-rtl-write-scope.sh", root, root / dz, authed, project_dir=None)
        _check("rtl.resolves_root_without_CLAUDE_PROJECT_DIR", rc_nocpd == 0,
               f"rc={rc_nocpd} (must resolve via git/hook-location)")

        # ── verif hook: canonical report hard-deny + run-scope allow from design CWD ──
        verif_runscope = str(root / dz / "verification" / "runs" / "x" / "tb.sv")
        rc_v_allow = _run("bb-hook-verif-write-scope.sh", root, root / dz, verif_runscope, project_dir=str(root))
        _check("verif.runscope_allowed_from_design_cwd", rc_v_allow == 0,
               f"rc={rc_v_allow} (run-scope TB evidence is writable)")
        verif_report = str(root / dz / "verification_release_report.json")
        rc_v_block = _run("bb-hook-verif-write-scope.sh", root, root / dz, verif_report, project_dir=str(root))
        _check("verif.canonical_report_blocked_from_design_cwd", rc_v_block == 2,
               f"rc={rc_v_block} (canonical report is script-only)")
        rc_v_frozen = _run("bb-hook-verif-write-scope.sh", root, root / dz, frozen, project_dir=str(root))
        _check("verif.frozen_gpgpu_blocked_from_design_cwd", rc_v_frozen == 2,
               f"rc={rc_v_frozen} (frozen core not a verif write target)")

    passed = sum(1 for t in _results if t[1])
    print(f"\n{passed}/{len(_results)} rtl/verif write-scope hook checks PASS")
    failed = [t[0] for t in _results if not t[1]]
    if failed:
        print("FAILED:", ", ".join(failed))
    return 0 if passed == len(_results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
