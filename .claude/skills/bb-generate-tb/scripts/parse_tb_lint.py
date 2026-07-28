#!/home/s8/Babel/.venv/bin/python
"""parse_tb_lint.py — Phase 3: lint the generated TB.

Two TB types, selected by ``--tb-type``:

  * ``sv``  (default, engine=xcelium) — run ``xrun -lint -sv`` on the RTL flist + TB and
    parse Xcelium diagnostics (``xmvlog: *E,...`` blocks lint_clean; ``*W`` non-blocking),
    plus SV structural checks (initial / $finish / timescale).

  * ``cpp`` (engine=verilator) — the TB is C++, not SV, so ``xrun -lint`` does not apply.
    Instead: C++ structural checks on ``tb_<top>.cpp`` (V<top>.h include, verilated_cov.h,
    ``VerilatedCov::write``, ``dut->final()``, the ``Coverage:`` functional hook) gate
    lint_clean, and an **advisory** ``slang --lint-only`` pass on the RTL flist (license-free,
    ms) predicts non-synthesizable constructs that would later cause VERILATOR_BUILD_FAILED.
    slang is non-blocking here because the authoritative C++ compile happens in bb-invoke-verilator.
"""
from __future__ import annotations
import argparse
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_XRUN_VERSION = "26.03"   # cadence_tool_versions.md

XRUN_DIAG = re.compile(
    r"(?P<tool>xmvlog|xrun|xmelab|xmsc|ncvlog):\s*\*(?P<sev>[EWI]),"
    r"(?P<rule>[^,\s]+)\s*\((?P<file>[^,)]+),\s*(?P<line>\d+)\)\s*(?P<msg>.*)$"
)


def _sh(cmd: str, **kw) -> str:
    return subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True, **kw).stdout


HARNESS_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ENV_SCRIPT = HARNESS_ROOT / ".claude" / "scripts" / "cadence_env.sh"


def source_prefix(env_script: str) -> str:
    p = Path(env_script)
    if not p.is_absolute():
        p = HARNESS_ROOT / p
    if p.is_file():
        return f"source {shlex.quote(str(p))} >/dev/null 2>&1; "
    return ""


def _have_xrun(env_script: str) -> str:
    env = source_prefix(env_script)
    return _sh(f"{env}"
               "command -v xrun >/dev/null 2>&1 && xrun -version 2>&1 | head -3").strip()


def _run_xrun_lint(file_list: str, tb_top: str, log_path: Path,
                   xmlibdir: str, timeout_s: int, env_script: str) -> int:
    env = source_prefix(env_script)
    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} xrun -lint -sv -64 "
           f"-xmlibdir {shlex.quote(xmlibdir)} -f {shlex.quote(file_list)} {shlex.quote(tb_top)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_path.write_text((proc.stdout or "") + (proc.stderr or "")
                        + f"\nexit:{proc.returncode}\n")
    return proc.returncode


def _parse_log(log_path: Path) -> tuple[list[dict], list[dict]]:
    errors, warnings = [], []
    if not log_path.is_file():
        return errors, warnings
    for line in log_path.read_text(errors="replace").splitlines():
        m = XRUN_DIAG.search(line)
        if not m:
            continue
        sev = {"E": "error", "W": "warning", "I": "info"}[m.group("sev").upper()]
        entry = {
            "file": m.group("file").strip(), "line": int(m.group("line")),
            "rule": m.group("rule"), "tool": m.group("tool"),
            "msg": m.group("msg").strip().rstrip(","),
        }
        if sev == "error":
            errors.append(entry)
        elif sev == "warning":
            warnings.append(entry)
    return errors, warnings


def _structural_check(tb_path: str) -> list[dict]:
    """Mirror the open-source structural lint (initial / $finish / timescale)."""
    issues = []
    text = Path(tb_path).read_text(errors="replace") if Path(tb_path).is_file() else ""
    if not re.search(r"\binitial\b", text):
        issues.append({"severity": "HIGH", "message": "No initial block found"})
    if "$finish" not in text and "$stop" not in text:
        issues.append({"severity": "HIGH", "message": "No simulation termination ($finish/$stop)"})
    if "timescale" not in text:
        issues.append({"severity": "MEDIUM", "message": "No `timescale directive"})
    if re.search(r"#\d+", text) and "timescale" not in text:
        issues.append({"severity": "MEDIUM", "message": "Delay used without timescale"})
    issues.extend(_check_bb_test_end_no_finish(text))
    return issues


# A per-test verdict-marker helper that also $finish/$stop is a TB-orchestration hazard:
# the first passing test terminates the whole suite, hiding every later test (the marker
# protocol contract is "record, do not steer" — evidence-model.md §5). Catches the
# WP-DRAM class of defect (lesson bb-test-end-that-unconditionally-finishes-on-pass...).
_BB_TEST_END_HELPER_RE = re.compile(
    r"\b(task|function)\s+(?:automatic\s+|static\s+)?([A-Za-z_]\w*\s*\.\s*)?"
    r"([A-Za-z_]\w*\s*=\s*)?(?:void\s+)?"
    r"(bb_test_end|bb_testend|bbtest_end|test_end)\b",
    re.IGNORECASE,
)


def _check_bb_test_end_no_finish(text: str) -> list[dict]:
    """If a task/function named bb_test_end* contains $finish/$stop, flag it HIGH.
    The per-test verdict recorder must NEVER terminate simulation — only the top-level
    suite orchestrator may $finish. Returns a list of issues (empty if clean)."""
    issues: list[dict] = []
    # strip // line comments and /* */ block comments so a $finish mentioned in a comment
    # does not false-trigger (only real calls count).
    stripped = re.sub(r"/\*.*?\*/", " ", text, flags=re.DOTALL)
    stripped = re.sub(r"//[^\n]*", "", stripped)
    # find each bb_test_end helper declaration and walk its body to the matching endtask/endfunction
    for m in _BB_TEST_END_HELPER_RE.finditer(stripped):
        kind = m.group(1).lower()
        end_kw = "endtask" if kind == "task" else "endfunction"
        body_start = m.end()
        tail = stripped[body_start:]
        end_idx = tail.find(end_kw)
        body = tail if end_idx < 0 else tail[:end_idx]
        if re.search(r"\$(finish|stop)\b", body):
            issues.append({
                "severity": "HIGH",
                "message": ("bb_test_end helper terminates simulation with "
                            "$finish/$stop — the per-test verdict marker must record "
                            "and RETURN; only the top-level suite orchestrator may "
                            "end sim (evidence-model.md §5: 'record, do not steer'). "
                            "A PASS here hides every later test in the suite."),
            })
    return issues


SLANG_DIAG = re.compile(
    r"^(?P<file>[^:\s][^:]*):(?P<line>\d+):(?:(?P<col>\d+):)?\s*"
    r"(?P<sev>error|warning):\s*(?P<msg>.*)$"
)


def _structural_check_cpp(tb_path: str, top: str) -> list[dict]:
    """C++ TB structural checks for engine=verilator (gate lint_clean)."""
    issues = []
    text = Path(tb_path).read_text(errors="replace") if Path(tb_path).is_file() else ""
    if f'"V{top}.h"' not in text:
        issues.append({"severity": "HIGH",
                       "message": f'Missing #include "V{top}.h" (Verilator-generated header)'})
    if "verilated.h" not in text:
        issues.append({"severity": "HIGH", "message": "Missing #include verilated.h"})
    if "verilated_cov.h" not in text:
        issues.append({"severity": "HIGH",
                       "message": "Missing #include verilated_cov.h (coverage collection)"})
    if "VerilatedCov::write(" not in text:
        issues.append({"severity": "HIGH",
                       "message": "Missing VerilatedCov::write() -- no coverage.dat would be produced"})
    if "dut->final()" not in text:
        issues.append({"severity": "HIGH", "message": "Missing dut->final() (Verilator requires it)"})
    if not re.search(r'printf\s*\(\s*"Coverage:', text):
        issues.append({"severity": "MEDIUM",
                       "message": 'No printf("Coverage: ...") functional hook for parse_verilator'})
    if f"V{top}*" not in text and f"new V{top}" not in text:
        issues.append({"severity": "MEDIUM", "message": f"No V{top} instantiation detected"})
    return issues


def _run_slang_advisory(file_list: str, log_path: Path, top: str | None,
                        timeout_s: int, env_script: str) -> tuple[bool, list[dict], list[dict]]:
    """License-free slang --lint-only advisory on the RTL flist (non-blocking).

    Predicts non-synthesizable constructs that would later break the verilator build.
    slang may return rc=0 even with errors, so we parse the text, not the exit code.
    Returns (slang_ran, errors, warnings). slang_ran=False if slang is not installed.
    """
    env = source_prefix(env_script)
    present = _sh(f"{env}command -v slang >/dev/null 2>&1 && echo yes").strip()
    if present != "yes":
        log_path.write_text("slang not found on PATH; advisory skipped\n")
        return False, [], []

    top_arg = f"--top {shlex.quote(top)} " if top else ""
    cmd = f"{env}timeout {timeout_s} slang --lint-only {top_arg}-f {shlex.quote(file_list)}"
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_path.write_text((proc.stdout or "") + (proc.stderr or "")
                        + f"\nexit:{proc.returncode}\n")
    errors, warnings = [], []
    for line in log_path.read_text(errors="replace").splitlines():
        m = SLANG_DIAG.search(line)
        if not m:
            continue
        entry = {"file": m.group("file"), "line": int(m.group("line")),
                 "msg": m.group("msg").strip(), "col": m.group("col") or ""}
        if m.group("sev") == "error":
            errors.append(entry)
        else:
            warnings.append(entry)
    return True, errors, warnings


def _common_env(out_dir: str, stamp: str) -> tuple[Path, str, int]:
    log_path = Path(out_dir) / f"tb_lint_{stamp}.log"
    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_GENERATE_TB",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", "300")))
    return log_path, env_script, timeout_s


def _lint_cpp(tb_path: str, file_list: str | None, out_dir: str, stamp: str,
              design_name: str, top_module: str | None,
              env_script: str, timeout_s: int) -> dict:
    """engine=verilator: C++ structural checks (gate) + optional slang advisory (non-blocking)."""
    top = top_module or Path(tb_path).stem
    if top.startswith("tb_"):
        top = top[len("tb_"):]      # tb_<top>.cpp -> <top>

    issues = _structural_check_cpp(tb_path, top)
    tb_files = sorted(str(p) for p in Path(tb_path).parent.glob("*.cpp"))

    slang_log = Path(out_dir) / f"tb_lint_slang_{stamp}.log"
    slang_ran = False
    slang_errors: list[dict] = []
    slang_warnings: list[dict] = []
    error = None

    if not Path(tb_path).is_file():
        error = f"TB_TOP_NOT_FOUND: {tb_path}"
    elif file_list and Path(file_list).is_file():
        # Advisory only — predicts verilator build failures; never blocks lint_clean.
        slang_ran, slang_errors, slang_warnings = _run_slang_advisory(
            file_list, slang_log, top, timeout_s, env_script)
    else:
        error = "FILE_LIST_NOT_FOUND: slang advisory skipped (C++ structural lint only)"

    no_high = all(i["severity"] != "HIGH" for i in issues)
    lint_clean = no_high and Path(tb_path).is_file()

    return {
        "tb_type": "cpp",
        "issues": issues,
        "issue_count": len(issues),
        "errors": [],                 # C++ has no xrun errors; authoritative compile is verilator
        "warnings": [],
        "slang_ran": slang_ran,
        "slang_errors": slang_errors,
        "slang_warnings": slang_warnings,
        "slang_error_count": len(slang_errors),
        "tb_files": tb_files,
        "test_cases": len(tb_files),
        "lint_clean": lint_clean,
        "xrun_ran": False,
        "valid": lint_clean,
        "error": error,
        "log_path": str(slang_log) if slang_log.is_file() else None,
        "design_name": design_name,
        "stamp": stamp,
    }


def lint(tb_path: str, file_list: str | None, out_dir: str, stamp: str,
         design_name: str, tb_type: str = "sv",
         top_module: str | None = None) -> dict:
    log_path, env_script, timeout_s = _common_env(out_dir, stamp)
    Path(out_dir).mkdir(parents=True, exist_ok=True)

    if tb_type == "cpp":
        return _lint_cpp(tb_path, file_list, out_dir, stamp, design_name,
                         top_module, env_script, timeout_s)

    issues = _structural_check(tb_path)
    tb_files = sorted(str(p) for p in Path(tb_path).parent.glob("*.sv"))

    errors: list[dict] = []
    warnings: list[dict] = []
    lint_clean = False
    error = None
    xrun_ran = False

    if not Path(tb_path).is_file():
        error = f"TB_TOP_NOT_FOUND: {tb_path}"
    elif not file_list or not Path(file_list).is_file():
        # no RTL flist -> fall back to structural-only lint
        error = "FILE_LIST_NOT_FOUND: structural-only lint (xrun skipped)"
        lint_clean = (len([i for i in issues if i["severity"] == "HIGH"]) == 0)
    else:
        ver = _have_xrun(env_script)
        if not ver:
            error = "XRUN_NOT_FOUND: structural-only lint"
            lint_clean = (len([i for i in issues if i["severity"] == "HIGH"]) == 0)
        else:
            xmlibdir = f"{out_dir}/xrun_cache_{stamp}"
            rc = _run_xrun_lint(file_list, tb_path, log_path, xmlibdir, timeout_s, env_script)
            xrun_ran = True
            errors, warnings = _parse_log(log_path)
            lint_clean = (rc == 0 and len(errors) == 0)
            if rc == 124:
                error = "XRUN_LINT_TIMEOUT"

    return {
        "tb_type": "sv",
        "issues": issues,
        "issue_count": len(issues),
        "errors": errors,
        "warnings": warnings,
        "tb_files": tb_files,
        "test_cases": max(0, len(tb_files) - 2),  # exclude tb_top + coverage
        "lint_clean": lint_clean and all(i["severity"] != "HIGH" for i in issues),
        "xrun_ran": xrun_ran,
        "valid": lint_clean and all(i["severity"] != "HIGH" for i in issues),
        "error": error,
        "log_path": str(log_path) if log_path.is_file() else None,
        "design_name": design_name,
        "stamp": stamp,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tb-top", required=True)
    ap.add_argument("--file-list", default=None)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--tb-type", choices=["sv", "cpp"], default="sv",
                    help="TB language: sv (engine=xcelium, xrun -lint) | cpp (engine=verilator)")
    ap.add_argument("--top-module", default=None,
                    help="DUT top module (cpp: V<top>.h include check + slang --top)")
    args = ap.parse_args()

    report = lint(args.tb_top, args.file_list, args.out_dir, args.stamp, args.design_name,
                  tb_type=args.tb_type, top_module=args.top_module)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
