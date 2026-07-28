#!/home/s8/Babel/.venv/bin/python
"""build_release_flow_join.py — build the joined-evidence dict for assemble_release.py.

Reads stage reports, regression manifest, coverage ledger, requirement closure,
and the partial fanin_flow.json (from formal worker), then writes a complete
joined-evidence dict that satisfies fanin.check_fanin's full contract.

Usage:
  python build_release_flow_join.py --run-root <run_dir> --out <joined_flow.json>
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def load(path: Path) -> dict:
    """Load a stage/evidence JSON. A missing file returns {} so the joined flow carries a
    non-passed stage (fanin fails closed on the missing status) rather than crashing —
    EXCEPT the mandatory stage reports, which the caller loads via load_required()."""
    if not path.is_file():
        return {}
    return json.loads(path.read_text())


def load_required(path: Path) -> dict:
    """Mandatory stage report: absence is a hard, typed failure (never a silent empty)."""
    if not path.is_file():
        raise StageReportMissing(
            f"required stage report missing: {path}", stage=path.parent.name, path=path)
    return json.loads(path.read_text())


class StageReportMissing(RuntimeError):
    """Typed blocker: a stage produced evidence but never emitted its verif_<stage>_report.json.

    O14 / HV-HARNESS-SWEEP-01. HV-EMIT-01 added the deterministic stage-report emitter, but a
    round can still reach the release worker having never CALLED it (observed in
    run-1784907886: verif_dynamic_report.json + verif_formal_report.json absent while the
    stage dirs carried real evidence). The old behaviour for the optional stages was
    `load() -> {}`, i.e. a silent empty that the joined flow then carried as a stage with
    status None — indistinguishable from "this stage legitimately did not run". That is the
    exact fail-OPEN this guard closes: evidence-present + report-absent is a typed
    STAGE_REPORT_MISSING blocker, never a silent empty.
    """

    code = "STAGE_REPORT_MISSING"

    def __init__(self, message: str, *, stage: str, path: Path) -> None:
        super().__init__(message)
        self.stage = stage
        self.path = path


def _stage_ran(stage_dir: Path, report_path: Path) -> bool:
    """True when the stage directory carries evidence other than its own report.

    'Evidence' is any file or subdirectory under the stage dir besides the report itself:
    partition dirs + jg logs (formal), build/ + sim logs (dynamic), package manifests
    (test_package). A stage that never ran leaves no directory (or an empty one), so the
    guard cannot false-fire on a legitimately skipped stage (e.g. a no-formal profile).
    """
    if not stage_dir.is_dir():
        return False
    for entry in stage_dir.iterdir():
        if entry == report_path:
            continue
        if entry.is_dir():
            return True
        if entry.is_file():
            return True
    return False


def load_conditional(report_path: Path) -> dict:
    """Optional-by-profile stage report with an evidence-conditional fail-closed guard.

    - report present            -> load it.
    - report absent, no evidence -> {} (stage legitimately did not run for this profile).
    - report absent, evidence    -> raise StageReportMissing (typed blocker, O14).
    """
    if report_path.is_file():
        return json.loads(report_path.read_text())
    if _stage_ran(report_path.parent, report_path):
        raise StageReportMissing(
            f"stage '{report_path.parent.name}' produced evidence in "
            f"{report_path.parent} but never emitted {report_path.name} — run "
            f"assemble_verification_stage_report.py for this stage (HV-EMIT-01); "
            f"the release flow refuses to carry a silent empty stage",
            stage=report_path.parent.name, path=report_path)
    return {}


def main() -> int:
    ap = argparse.ArgumentParser(description="Build joined release flow evidence dict.")
    ap.add_argument("--run-root", required=True,
                    help="Path to runs/<run_tag>/ directory")
    ap.add_argument("--out", required=True, help="Output path for joined_flow.json")
    ap.add_argument("--profile", default=None,
                    help="verification profile JSON (thresholds/policy authority). "
                         "When omitted, profile is derived from the env stage report provenance.")
    ap.add_argument("--candidate-manifest", default=None,
                    help="sealed RTL candidate manifest.json — authority for rtl_candidate_id. "
                         "When omitted, candidate identity is taken from the stage reports.")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    run = Path(args.run_root)

    # --- Load all stage reports ---
    contract = load_required(run / "contract" / "verif_contract_report.json")
    env = load_required(run / "env" / "verif_env_report.json")
    # test_package + formal are optional BY PROFILE, but evidence-present + report-absent is
    # the HV-EMIT-01 regression → typed STAGE_REPORT_MISSING, never a silent {} (O14).
    test_package = load_conditional(run / "test_package" / "verif_test_package_report.json")
    dynamic = load_required(run / "regression" / "verif_dynamic_report.json")
    formal = load_conditional(run / "formal" / "verif_formal_report.json")
    coverage = load_required(run / "coverage" / "verif_coverage_report.json")
    regression_manifest = load(run / "regression" / "regression_manifest.json")
    coverage_ledger = load(run / "coverage" / "coverage_metric_ledger.json")
    req_closure = load(run / "coverage" / "requirement_closure.json")
    formal_fanin_flow = load(run / "formal" / "fanin_flow.json")

    # --- Candidate binding: authority is the sealed manifest, else the stage reports.
    # A single matching id is not trusted blindly — every stage report must agree (fanin
    # re-checks agreement), but the FLOW candidate is anchored to the sealed manifest. ---
    def _cand_from_reports(field: str) -> str | None:
        for rep in (contract, env, dynamic, formal, coverage):
            v = (rep.get("candidate", {}) or {}).get(field)
            if v:
                return v
        return None

    rtl_cid = None
    if args.candidate_manifest:
        man = load(Path(args.candidate_manifest))
        rtl_cid = (man.get("candidate_id") or man.get("id") or man.get("rtl_candidate_id")
                   or Path(args.candidate_manifest).parent.name)
    rtl_cid = rtl_cid or _cand_from_reports("rtl_candidate_id")
    verif_cid = _cand_from_reports("verif_candidate_id")

    # --- Profile: authority is the profile file, else derived from env report provenance. ---
    if args.profile:
        profile = load(Path(args.profile))
    else:
        env_prov = env.get("provenance", {}) or {}
        profile = {
            "profile_id": env_prov.get("profile_id"),
            "formal_required": bool(env_prov.get("formal_required", True)),
            "requires_tests": bool(env_prov.get("requires_tests", True)),
            "primary_dynamic_backend": (env.get("engine", {}) or {}).get("actual"),
            "coverage_targets": env_prov.get("coverage_targets", {}),
            "formal_policy": env_prov.get("formal_policy", {}),
        }

    # --- Plan: expected sets come from the compiled plan / contract report, never hardcoded.
    # The contract stage carries plan_id in provenance; expected job/partition/must-prove sets
    # come from the regression manifest and the formal fan-in flow the workers actually built. ---
    plan_id = (contract.get("provenance", {}) or {}).get("plan_id") \
        or (contract.get("outputs", [{}]) or [{}])[0].get("sha256")
    job_results_raw = regression_manifest.get("jobs", [])
    expected_job_ids = [j["job_id"] for j in job_results_raw]
    expected_partitions = formal_fanin_flow.get("expected_partitions", [])
    must_prove_ids = formal_fanin_flow.get("must_prove_ids", [])

    plan = {
        "plan_id": plan_id,
        "expected_job_ids": expected_job_ids,
        "expected_partitions": expected_partitions,
        "must_prove_ids": must_prove_ids,
        "property_set_id": None,
    }

    # --- Stages dict with status + candidate + provenance per stage ---
    def stage_entry(report: dict) -> dict:
        return {
            "status": report.get("status"),
            "candidate": {
                "verif_candidate_id": (
                    report.get("candidate", {}).get("verif_candidate_id")
                    if isinstance(report.get("candidate"), dict) else None
                ),
                "rtl_candidate_id": (
                    report.get("candidate", {}).get("rtl_candidate_id")
                    if isinstance(report.get("candidate"), dict) else None
                ),
            },
            "provenance": {
                "profile_id": (report.get("provenance", {}) or {}).get("profile_id"),
                "plan_id": (report.get("provenance", {}) or {}).get("plan_id"),
            },
        }

    stages = {
        "contract": stage_entry(contract),
        "env": stage_entry(env),
        "test_package": stage_entry(test_package),
        "dynamic": stage_entry(dynamic),
        "formal": stage_entry(formal),
        "coverage": stage_entry(coverage),
    }
    # NOTE: the `release` stage is intentionally NOT injected here. Fan-in runs BEFORE the
    # release report is assembled (the release worker calls check_fanin, then assembles); a
    # premature release=not_run entry would (correctly) fail check #2 "all present stages
    # passed". The release stage's own status is the OUTPUT of assemble_release, not an input.
    # NOTE: provenance is carried through from each stage report as-is (no hardcoded patch).
    # fanin.check_fanin re-checks profile_id/plan_id agreement across stages; forging a
    # uniform profile_id here would defeat that check, so it is intentionally NOT done.

    # --- job_results: map authoritative_verdict -> test_verdict for fanin ---
    job_results = []
    for j in job_results_raw:
        verdict = j.get("authoritative_verdict", "unknown")
        # fanin checks test_verdict == "pass"
        job_results.append({
            "job_id": j["job_id"],
            "test_verdict": verdict,
            "candidate_id": verif_cid,
            "verif_candidate_id": verif_cid,
            "package": j.get("package"),
        })

    # --- formal_results: reuse from formal worker's fanin_flow ---
    formal_results = formal_fanin_flow.get("formal_results", [])

    # --- coverage: clean is DERIVED from the coverage stage verdict (passed => clean). ---
    coverage_join = {
        "clean": coverage.get("status") == "passed",
        "ledger": coverage_ledger,
        "critical_holes": (coverage.get("metrics", {}) or {}).get("critical_holes"),
        "backend": (coverage.get("engine", {}) or {}).get("actual"),
    }

    # --- requirement_closure: valid is DERIVED from actual closed==total conservation. ---
    reqs = req_closure.get("requirements", [])
    closed_count = sum(1 for r in reqs if r.get("closed"))
    req_closure_join = {
        "valid": bool(reqs) and closed_count == len(reqs),
        "total": len(reqs),
        "closed": closed_count,
        "not_closed": len(reqs) - closed_count,
    }

    # --- waivers: valid=True, external_only=True, no ledger -> no authorized waivers ---
    waivers = {"valid": True, "external_only": True, "authorized_count": 0}

    # --- Build the full joined evidence dict ---
    # Flow identity is derived from the stage reports (env is authoritative), never hardcoded.
    design_name = env.get("design_name") or coverage.get("design_name")
    flow_id = env.get("flow_id") or coverage.get("flow_id")
    run_tag = env.get("run_tag") or run.name
    verif_iteration = (env.get("attempt", {}) or {}).get("verif_iteration", 1)
    # release evidence_grade is the MIN over domains (assemble_release re-derives it); carry the
    # env grade as a floor, never an optimistic constant.
    evidence_grade = env.get("evidence_grade", "tool-executed")

    flow = {
        "schema_version": "1.0",
        "design_name": design_name,
        "flow_id": flow_id,
        "run_tag": run_tag,
        "verif_iteration": verif_iteration,
        "evidence_grade": evidence_grade,
        "candidate": {"verif_candidate_id": verif_cid, "rtl_candidate_id": rtl_cid},
        "profile": profile,
        "plan": plan,
        "stages": stages,
        "job_results": job_results,
        "formal_results": formal_results,
        "coverage": coverage_join,
        "requirement_closure": req_closure_join,
        "waivers": waivers,
        # test_report projection inputs
        "test_report_inputs": [],
        # lessons: populated after bb-capture-lesson (injected before final assemble)
        "lessons": None,
        "lessons_declined": None,
    }

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(flow, indent=2 if args.pretty else None))
    print(f"Wrote joined flow evidence to: {out}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    # A missing mandatory/evidence-backed stage report is a TYPED blocker, not a bare
    # traceback: the release worker must see BLOCKED_TOOL/STAGE_REPORT_MISSING and refuse
    # to hand-assemble the flow (HV-EMIT-01 lesson, O14).
    try:
        raise SystemExit(main())
    except StageReportMissing as exc:
        print(json.dumps({
            "error": exc.code,
            "stage": exc.stage,
            # str(): a PosixPath is not JSON-serializable — without this the typed handler
            # itself raises TypeError and the caller gets a bare traceback instead of the
            # STAGE_REPORT_MISSING envelope (caught by e2e.typed_stderr_not_traceback).
            "path": str(exc.path),
            "detail": str(exc),
            "remediation": (
                "Emit the stage report with "
                "assemble_verification_stage_report.py --stage <stage> ... "
                "then re-run build_release_flow_join.py. Do NOT hand-write the joined flow."
            ),
        }, indent=2), file=sys.stderr)
        raise SystemExit(2) from exc
