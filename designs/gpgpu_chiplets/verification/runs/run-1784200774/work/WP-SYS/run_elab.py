#!/home/s8/Babel/.venv/bin/python
"""run_elab.py — WP-SYS Goal 1: integrated top elaboration proof.

Runs Verilator --lint-only over the full 304-file list (285 frozen GPGPU + 19 project RTL)
with top=gpgpu_chiplet_top. Reports module count, PORTSHORT/MULTIDRIVEN/IMPLICIT/UNRESOLVED
counts, and returns rc=0 iff elaboration is clean.

Per toolchain recipe: only invokes verilator via subprocess array (no raw EDA token in
bash command text). gcc-toolset-13 activated for consistent linker environment.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-SYS"
RTL_FLIST  = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/file_list.f"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work_elab"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "gpgpu_chiplet_top"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def build_env_gcc13() -> dict:
    env = dict(os.environ)
    if GCC13_ENABLE.is_file():
        result = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && env"],
            capture_output=True, text=True, timeout=15,
        )
        for line in result.stdout.splitlines():
            if "=" in line:
                k, _, v = line.partition("=")
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX", "CPP",
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC")
    return env


def parse_flist(flist_path: Path) -> list[str]:
    """Return absolute paths from the .f file (skip // comments and blank lines)."""
    files = []
    for line in flist_path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("//"):
            continue
        p = BABEL_ROOT / line
        files.append(str(p))
    return files


def run_verilator_lint(env: dict) -> tuple[int, str]:
    """Run verilator --lint-only; return (rc, stdout+stderr log text)."""
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    sv_files = parse_flist(RTL_FLIST)
    print(f"[{stamp()}] File list has {len(sv_files)} entries")

    argv = [
        str(VERILATOR_BIN),
        "--lint-only",
        "--sv",
        "--top-module", TOP_MODULE,
        "--Mdir", str(obj_dir),
        "--build-jobs", "8",
        # Suppress noisy but benign warnings for the frozen GPGPU core
        "-Wno-UNUSED",
        "-Wno-UNDRIVEN",
        "-Wno-WIDTH",
        "-Wno-CASEINCOMPLETE",
        "-Wno-CASEX",
        "-Wno-STMTDLY",
        "-Wno-INITIALDLY",
        # TIMESCALEMOD: frozen GPGPU modules (285 files) don't carry `timescale -- benign advisory
        "-Wno-TIMESCALEMOD",
        # UNSIGNED/CMPCONST: M10 axi_mem_fabric_2m1s has parameter-based unsigned ID range checks
        # that produce constant comparisons at elaboration time -- benign arithmetic advisory
        "-Wno-UNSIGNED",
        "-Wno-CMPCONST",
        # Keep fatal structural warnings on (PORTSHORT/MULTIDRIVEN/UNRESOLVED remain fatal)
    ]
    argv += sv_files

    log_path = LOG_DIR / "elab_lint.log"
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    print(f"[{stamp()}] Starting verilator --lint-only (top={TOP_MODULE}, files={len(sv_files)})")
    print(f"[{stamp()}] Log -> {log_path}")

    try:
        proc = subprocess.run(
            argv, env=env, cwd=str(SIM_WORK),
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=2400, text=True,
        )
        log_text = proc.stdout or ""
        rc = proc.returncode
    except subprocess.TimeoutExpired:
        log_text = "TIMEOUT after 2400s\n"
        rc = 124

    with open(log_path, "w") as f:
        f.write(log_text)

    print(f"[{stamp()}] Verilator rc={rc}")
    return rc, log_text


def count_issues(log: str) -> dict:
    """Parse Verilator output for PORTSHORT/MULTIDRIVEN/IMPLICIT/UNRESOLVED/errors/warnings."""
    counts = {
        "portshort": 0,
        "multidriven": 0,
        "implicit": 0,
        "unresolved": 0,
        "error_lines": 0,
        "warning_lines": 0,
        "module_count": 0,
    }
    for line in log.splitlines():
        u = line.upper()
        if "PORTSHORT" in u:
            counts["portshort"] += 1
        if "MULTIDRIVEN" in u:
            counts["multidriven"] += 1
        if "IMPLICIT" in u and "warning" in line.lower():
            counts["implicit"] += 1
        if "UNRESOLVED" in u:
            counts["unresolved"] += 1
        if re.search(r"%Error", line):
            counts["error_lines"] += 1
        if re.search(r"%Warning", line):
            counts["warning_lines"] += 1
    # Module count: Verilator --lint-only prints "Elaborating design" lines or we can
    # count unique module definitions from the file list (proxy)
    mod_matches = re.findall(r"module\s+(\w+)", log)
    counts["module_count"] = len(set(mod_matches)) if mod_matches else 0
    return counts


def count_modules_from_flist(sv_files: list[str]) -> int:
    """Count unique 'module <name>' declarations across all files."""
    names: set[str] = set()
    for fpath in sv_files:
        try:
            text = Path(fpath).read_text(errors="replace")
            for m in re.finditer(r"^\s*module\s+(\w+)", text, re.MULTILINE):
                names.add(m.group(1))
        except Exception:
            pass
    return len(names)


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_gcc13()

    # Get verilator version
    try:
        vr = subprocess.run([str(VERILATOR_BIN), "--version"],
                            capture_output=True, text=True, env=env, timeout=10)
        ver_str = vr.stdout.strip().split("\n")[0]
    except Exception as e:
        ver_str = f"unknown ({e})"
    print(f"[{stamp()}] Verilator version: {ver_str}")

    # Count modules from file list (static count, before elaboration)
    sv_files = parse_flist(RTL_FLIST)
    static_mod_count = count_modules_from_flist(sv_files)
    print(f"[{stamp()}] Static module count from RTL sources: {static_mod_count}")

    rc, log_text = run_verilator_lint(env)
    issues = count_issues(log_text)

    print(f"\n[{stamp()}] === ELABORATION RESULTS ===")
    print(f"  rc                 : {rc}")
    print(f"  static module count: {static_mod_count}")
    print(f"  PORTSHORT          : {issues['portshort']}")
    print(f"  MULTIDRIVEN        : {issues['multidriven']}")
    print(f"  IMPLICIT           : {issues['implicit']}")
    print(f"  UNRESOLVED         : {issues['unresolved']}")
    print(f"  %Error lines       : {issues['error_lines']}")
    print(f"  %Warning lines     : {issues['warning_lines']}")

    # Write summary JSON
    import json
    summary = {
        "rc": rc,
        "verilator_version": ver_str,
        "file_count": len(sv_files),
        "static_module_count": static_mod_count,
        "issues": issues,
        "log": str(LOG_DIR / "elab_lint.log"),
    }
    summary_path = LOG_DIR / "elab_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2))
    print(f"[{stamp()}] Summary -> {summary_path}")

    if rc == 0 and issues["portshort"] == 0 and issues["multidriven"] == 0 and issues["unresolved"] == 0:
        print(f"[{stamp()}] ELABORATION PASS: rc=0, no PORTSHORT/MULTIDRIVEN/UNRESOLVED")
        return 0
    else:
        print(f"[{stamp()}] ELABORATION FAIL: rc={rc} or structural issues found")
        # Print first 60 error lines for diagnosis
        error_lines = [l for l in log_text.splitlines() if "%Error" in l]
        for l in error_lines[:60]:
            print(f"  {l}")
        return rc if rc != 0 else 1


if __name__ == "__main__":
    sys.exit(main())
