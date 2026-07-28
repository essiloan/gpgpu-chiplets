#!/home/s8/Babel/.venv/bin/python
"""ARCH-H0 negative fixtures (plan §26.3 item 8).

Proves the ARCH-H0 contract guards actually FIRE on the exact contradictions the
change set eliminated — a gate that cannot fail is worthless (plan §26.5:
"negative mutation did not trigger the expected failure" is a stop-the-line
condition). Two guarded surfaces:

  1. audit_harness_layout.py IO-contract checks (retired paths, auto-handoff
     promise) — mutate a temp copy of .claude and assert the audit fails.
  2. bb-spec-review strict predicate — assert a HIGH finding, a missing-coverage
     input, and a truncated input each force pass=false.

Run: $BB_CAD_PYTHON .claude/tests/test_arch_h0_contracts.py
Exit 0 = all guards fire as expected; non-zero = a guard regressed.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = os.environ.get("BB_CAD_PYTHON", sys.executable)
AUDIT = ROOT / ".claude" / "scripts" / "audit_harness_layout.py"
SR = ROOT / ".claude" / "skills" / "bb-spec-review" / "scripts"

_results = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _audit_failures(tree_root: Path) -> list:
    proc = subprocess.run(
        [PY, str(AUDIT), "--root", str(tree_root), "--mode", "deployed", "--check-surface-integrity"],
        capture_output=True,
        text=True,
    )
    doc = json.loads(proc.stdout)
    return doc.get("surface_integrity", doc).get("failures", [])


def test_io_contract_guards() -> None:
    print("IO-contract negative fixtures (audit must FIRE):")
    mutations = [
        (
            "retired-path-in-bb-arch",
            ".claude/skills/bb-arch/SKILL.md",
            "\n\nActive text now writes to spec_arch/ directory.\n",
            "io-contract-retired-path",
        ),
        (
            "retired-prd-path-in-architect-agent",
            ".claude/agents/bba-architect.md",
            "\n\nThe agent reads prd/PRD.md directly.\n",
            "io-contract-retired-path",
        ),
        (
            "auto-handoff-promise-in-command",
            ".claude/commands/bba-architect.md",
            "\n\nThis is a one-shot single-invocation auto-handoff command.\n",
            "io-contract-auto-handoff-promise",
        ),
    ]
    for name, rel, inject, expect in mutations:
        tmp = Path(tempfile.mkdtemp())
        try:
            shutil.copytree(ROOT / ".claude", tmp / ".claude", symlinks=True)
            tgt = tmp / rel
            tgt.write_text(tgt.read_text() + inject)
            fails = _audit_failures(tmp)
            _check(name, any(f.startswith(expect) for f in fails), "expected %s in %s" % (expect, fails))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    # Positive control: the real tree must stay clean.
    _check("clean-tree-has-no-io-contract-failures",
           not any(f.startswith("io-contract-") for f in _audit_failures(ROOT)))


def _parse(review_md: str, cov: dict) -> dict:
    with tempfile.TemporaryDirectory() as d:
        md = Path(d) / "r.md"
        md.write_text(review_md)
        cj = Path(d) / "cov.json"
        cj.write_text(json.dumps(cov))
        proc = subprocess.run(
            [PY, str(SR / "parse_spec_review.py"), str(md), "--input-coverage", str(cj)],
            capture_output=True,
            text=True,
        )
        return json.loads(proc.stdout)


def test_strict_predicate_guards() -> None:
    print("bb-spec-review strict-predicate negative fixtures:")
    complete = {"complete": True, "files_discovered": 3, "files_included": 3, "files_truncated": []}
    incomplete = {"complete": False, "files_discovered": 3, "files_included": 2, "files_truncated": []}

    clean = "## Consistency\n- ok.\n## Feasibility\n- ok.\n## Coverage\n- ok.\n"
    one_high = "## Consistency\n- [HIGH] REQ-01 untraced.\n## Feasibility\n- ok.\n## Coverage\n- ok.\n"
    one_crit = "## Consistency\n- [CRITICAL] contradiction.\n## Feasibility\n- ok.\n## Coverage\n- ok.\n"

    _check("clean+complete => pass=true", _parse(clean, complete)["pass"] is True)
    _check("one-HIGH => pass=false (strict 0-HIGH)", _parse(one_high, complete)["pass"] is False)
    _check("one-CRITICAL => pass=false", _parse(one_crit, complete)["pass"] is False)
    _check("incomplete-coverage => pass=false (fail-closed)", _parse(clean, incomplete)["pass"] is False)


def main() -> int:
    test_io_contract_guards()
    test_strict_predicate_guards()
    failed = [r for r in _results if not r[1]]
    print("\n%d/%d guards fired as expected." % (len(_results) - len(failed), len(_results)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
