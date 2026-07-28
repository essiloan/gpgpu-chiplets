#!/home/s8/Babel/.venv/bin/python
"""Tests + negative mutations for bb-hook-verif-bash-runner-policy.sh (O2, HV-HARNESS-SWEEP-01).

The hook was DOCUMENTED in doc/cadence_harness/cadence-harness-guide.md:543 but did not exist
on disk and was not registered in settings.json — verification workers ran without the sibling
bare-EDA-binary gate that rtl workers have. This suite pins the two properties that matter:

  POSITIVE  a bare EDA binary (xrun/jaspergold/jg/verilator/iverilog/vvp) at a command
            boundary, NOT routed through the verification spine, is BLOCKED (exit 2).
  NEGATIVE  the gate is INTENTIONALLY NARROW and must NOT false-block:
              - verilator_coverage (trailing-boundary must reject the 'verilator' prefix)
              - a path/filename that merely contains an EDA name (./logs/xrun.log)
              - python scripts, git, grep, ls
              - anything already routed via scheduler.py / job_runner.py /
                rtl_job_runner.py / probe_capabilities.py
              - a non-Bash tool call (pass-through)

A false-block here is as harmful as a false-pass: it would break every legitimate verification
command, which is exactly the HV-ARCH-HOOK-01 failure mode. So the negative set is the larger
half of this suite.

Run:  $BB_CAD_PYTHON .claude/tests/test_verif_bash_runner_policy_hook.py
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HOOK_SRC = REPO / ".claude" / "hooks" / "bb-hook-verif-bash-runner-policy.sh"
COMMON_SRC = REPO / ".claude" / "hooks" / "lib" / "common.sh"
SETTINGS = REPO / ".claude" / "settings.json"

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


def _make_repo(tmp: Path) -> Path:
    root = tmp / "repo"
    (root / ".claude" / "hooks" / "lib").mkdir(parents=True)
    shutil.copy(HOOK_SRC, root / ".claude" / "hooks" / HOOK_SRC.name)
    shutil.copy(COMMON_SRC, root / ".claude" / "hooks" / "lib" / "common.sh")
    return root


def _run(root: Path, command: str, tool: str = "Bash") -> int:
    """Invoke the hook with a synthetic PreToolUse payload; return its exit code."""
    hook = root / ".claude" / "hooks" / HOOK_SRC.name
    stdin = json.dumps({"tool_name": tool, "tool_input": {"command": command}})
    p = subprocess.run(["bash", str(hook)], input=stdin, capture_output=True,
                       text=True, cwd=str(root))
    return p.returncode


# commands that MUST be blocked (bare EDA binary, not spine-routed)
_BLOCK = [
    ("bare_xrun", "xrun -64bit tb.sv"),
    ("bare_jaspergold", "jaspergold -batch fpv.tcl"),
    ("bare_jg", "jg -batch fpv.tcl"),
    ("bare_verilator", "verilator --cc --exe tb.cpp"),
    ("bare_iverilog", "iverilog -o sim tb.sv"),
    ("bare_vvp", "vvp sim"),
    ("after_semicolon", "cd /tmp; xrun tb.sv"),
    ("after_pipe_chain", "echo go && jaspergold -batch x.tcl"),
    ("with_env_prefix_semicolon", "source env.sh; verilator --cc top.sv"),
]

# commands that MUST NOT be blocked (the narrowness contract)
_ALLOW = [
    ("verilator_coverage_not_verilator", "verilator_coverage --annotate cov coverage.dat"),
    ("path_containing_xrun", "grep -n ERROR ./logs/xrun.log"),
    ("path_containing_jg", "cat runs/r1/formal/jg_summary.txt"),
    ("python_script", "/home/s8/Babel/.venv/bin/python .claude/scripts/verification/fanin.py"),
    ("routed_scheduler", "$BB_CAD_PYTHON .claude/scripts/verification/scheduler.py --design d"),
    ("routed_job_runner", "$BB_CAD_PYTHON .claude/scripts/verification/job_runner.py run --config j.json"),
    ("routed_rtl_job_runner", "$BB_CAD_PYTHON .claude/scripts/rtl_job_runner.py run --config j.json"),
    ("routed_probe", "$BB_CAD_PYTHON .claude/scripts/verification/probe_capabilities.py"),
    # ── allowlist-LOAD-BEARING cases ───────────────────────────────────────────
    # These carry a bare EDA token AT a word boundary (" xrun ", " jg ", " verilator"),
    # so the bare-binary regex DOES match them; only the spine-routed allowlist keeps
    # them passing. Without these, deleting the allowlist would be a vacuous mutation
    # (the plain routed cases above contain no EDA token at all and never reach it).
    ("routed_scheduler_carrying_xrun_arg",
     "$BB_CAD_PYTHON .claude/scripts/verification/scheduler.py --design d --tool xrun"),
    ("routed_job_runner_carrying_jg_arg",
     "$BB_CAD_PYTHON .claude/scripts/verification/job_runner.py run --engine jg --config j.json"),
    ("routed_probe_carrying_verilator_arg",
     "$BB_CAD_PYTHON .claude/scripts/verification/probe_capabilities.py --bin verilator"),
    ("plain_git", "git status --short"),
    ("plain_ls", "ls -la designs/gpgpu_chiplets/verification"),
    ("word_inside_identifier", "echo my_verilator_wrapper_done"),
    ("empty_command", ""),
]


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = _make_repo(Path(td))

        for name, cmd in _BLOCK:
            _check("block." + name, _run(root, cmd) == 2,
                   "expected exit 2 (blocked) for: %s" % cmd)

        for name, cmd in _ALLOW:
            rc = _run(root, cmd)
            _check("allow." + name, rc == 0,
                   "expected exit 0 (allowed) but got %d for: %s" % (rc, cmd))

        # a non-Bash tool must pass straight through even with an EDA-looking payload
        _check("allow.non_bash_tool_passthrough",
               _run(root, "xrun tb.sv", tool="Write") == 0,
               "hook must only act on tool_name=Bash")

        # the hook must be REGISTERED — an unwired hook is a silent no-op (the O2 defect)
        reg = SETTINGS.read_text()
        _check("registered.in_settings_pretooluse_bash",
               "bb-hook-verif-bash-runner-policy.sh" in reg,
               "hook file exists but is not wired in settings.json")
        # and it must sit in a Bash matcher group
        st = json.loads(reg)
        bash_groups = [g for g in st["hooks"]["PreToolUse"] if g.get("matcher") == "Bash"]
        wired_in_bash = any(
            "bb-hook-verif-bash-runner-policy.sh" in h.get("command", "")
            for g in bash_groups for h in g.get("hooks", []))
        _check("registered.under_bash_matcher", wired_in_bash,
               "must be registered under a PreToolUse matcher='Bash' group")

    total = len(_results)
    failed = [t[0] for t in _results if not t[1]]
    print("\n%d/%d verif bash-runner-policy checks PASS" % (total - len(failed), total))
    if failed:
        print("FAILED: " + ", ".join(failed))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
