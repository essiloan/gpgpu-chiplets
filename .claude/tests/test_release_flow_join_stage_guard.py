#!/home/s8/Babel/.venv/bin/python
"""O14 / HV-HARNESS-SWEEP-01 — build_release_flow_join.py STAGE_REPORT_MISSING guard.

The defect (observed in run-1784907886): HV-EMIT-01 added the deterministic stage-report
emitter, but a round can still reach the release worker having never CALLED it. The optional
stages (test_package, formal) were loaded with `load() -> {}` on absence, so a stage that
produced 257 files of real evidence but no verif_<stage>_report.json was carried into the
joined flow as `status: None` — indistinguishable from "legitimately did not run". Fail-OPEN.

The guard: evidence-present + report-absent => typed StageReportMissing (STAGE_REPORT_MISSING),
exit 2 with a typed stderr line. Evidence-absent (stage never ran) => {} is still legal, so a
no-formal profile cannot false-fire.

Negative mutations (each MUST break a check here):
  M1: revert load_conditional -> load  (silent empty)      => guard.evidence_present_report_absent fails
  M2: make _stage_ran always return True                   => guard.stage_never_ran_is_legal fails
  M3: drop the report-itself exclusion in _stage_ran        => guard.report_only_dir_is_not_evidence fails
"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / ".claude" / "scripts" / "verification" / "build_release_flow_join.py"
VENV_PY = ROOT / ".venv" / "bin" / "python"

sys.path.insert(0, str(SCRIPT.parent))
import build_release_flow_join as brfj  # noqa: E402

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


def _report(stage: str) -> dict:
    """A minimally-shaped stage report (only the fields the join reads)."""
    return {
        "schema_version": "1.0",
        "artifact_type": f"verif_{stage}_report",
        "stage": stage,
        "status": "passed",
        "design_name": "fixturedesign",
        "flow_id": "VERIF-fixturedesign-1",
        "run_tag": "run-1",
        "evidence_grade": "tool-executed",
        "candidate": {"verif_candidate_id": "VER-1", "rtl_candidate_id": "RTL-C-0001"},
        "provenance": {"profile_id": "p1", "plan_id": "plan1"},
        "metrics": {},
        "engine": {},
    }


def _make_run(tmp: Path, *, formal_evidence: bool, formal_report: bool) -> Path:
    """Build a run tree. The mandatory stages always get their reports; `formal` is the
    optional stage under test."""
    run = tmp / "run-1"
    for stage, sub in (("contract", "contract"), ("env", "env"),
                       ("dynamic", "regression"), ("coverage", "coverage")):
        d = run / sub
        d.mkdir(parents=True, exist_ok=True)
        name = "verif_dynamic_report.json" if stage == "dynamic" else f"verif_{stage}_report.json"
        (d / name).write_text(json.dumps(_report(stage)))
    fd = run / "formal"
    if formal_evidence or formal_report:
        fd.mkdir(parents=True, exist_ok=True)
    if formal_evidence:
        # real evidence: a partition dir with a jg log (exactly the run-1784907886 shape)
        part = fd / "FIREWALL"
        part.mkdir(parents=True, exist_ok=True)
        (part / "jg.log").write_text("proven\n")
    if formal_report:
        (fd / "verif_formal_report.json").write_text(json.dumps(_report("formal")))
    return run


def _run_script(run: Path, out: Path) -> tuple[int, str]:
    p = subprocess.run([str(VENV_PY), str(SCRIPT), "--run-root", str(run), "--out", str(out)],
                       capture_output=True, text=True, cwd=str(ROOT))
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)

        # ── 1. evidence present + report absent => typed STAGE_REPORT_MISSING (the O14 fix) ──
        run = _make_run(tmp / "a", formal_evidence=True, formal_report=False)
        raised = ""
        try:
            brfj.load_conditional(run / "formal" / "verif_formal_report.json")
        except brfj.StageReportMissing as e:
            raised = f"{e.code}:{e.stage}"
        except Exception as e:  # wrong exception type is a failure
            raised = f"WRONG:{type(e).__name__}"
        _check("guard.evidence_present_report_absent",
               raised == "STAGE_REPORT_MISSING:formal",
               f"got {raised!r}, want 'STAGE_REPORT_MISSING:formal'")

        # ── 2. stage never ran (no dir at all) => {} is legal (no-formal profile) ──
        run2 = _make_run(tmp / "b", formal_evidence=False, formal_report=False)
        try:
            got = brfj.load_conditional(run2 / "formal" / "verif_formal_report.json")
            _check("guard.stage_never_ran_is_legal", got == {}, f"got {got!r}")
        except Exception as e:
            _check("guard.stage_never_ran_is_legal", False, f"raised {type(e).__name__}: {e}")

        # ── 3. a dir containing ONLY the report is not "other evidence" ──
        run3 = _make_run(tmp / "c", formal_evidence=False, formal_report=True)
        rp = run3 / "formal" / "verif_formal_report.json"
        _check("guard.report_only_dir_is_not_evidence",
               brfj._stage_ran(rp.parent, rp) is False,
               "a stage dir holding only its own report must not count as evidence")

        # ── 4. report present => loaded normally (status carried, not None) ──
        try:
            got3 = brfj.load_conditional(rp)
            _check("guard.report_present_loads", got3.get("status") == "passed", f"got {got3!r}")
        except Exception as e:
            _check("guard.report_present_loads", False, f"raised {type(e).__name__}: {e}")

        # ── 5. end-to-end: the script exits 2 with a TYPED stderr line, not a bare traceback ──
        rc, out = _run_script(run, tmp / "a" / "joined.json")
        _check("e2e.exit_2_on_stage_report_missing", rc == 2, f"rc={rc}")
        _check("e2e.typed_stderr_not_traceback",
               "STAGE_REPORT_MISSING" in out and "Traceback" not in out,
               f"out={out[:200]!r}")
        _check("e2e.stderr_names_the_stage", "formal" in out, f"out={out[:200]!r}")

        # ── 6. mandatory stage report absent still fails closed (unchanged behaviour) ──
        run4 = _make_run(tmp / "d", formal_evidence=False, formal_report=True)
        (run4 / "coverage" / "verif_coverage_report.json").unlink()
        rc4, out4 = _run_script(run4, tmp / "d" / "joined.json")
        _check("e2e.mandatory_report_absent_fails", rc4 != 0, f"rc={rc4}")

    total = len(_results)
    passed = sum(1 for t in _results if t[1])
    print(f"\n{passed}/{total} STAGE_REPORT_MISSING guard checks PASS")
    if passed != total:
        print("FAILED: " + ", ".join(t[0] for t in _results if not t[1]))
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
