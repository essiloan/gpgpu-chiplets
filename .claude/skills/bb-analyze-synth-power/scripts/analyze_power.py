#!/home/s8/Babel/.venv/bin/python
"""analyze_power.py — synthesis-stage power evaluator (bb-analyze-synth-power).

Produces synth_power_report.json (stage=power). Method-neutral; the parse is deterministic and
the methodology/typed-failure is the worker's value (synthesis refactor plan §9.7/§4.5).

Execution modes:
  consume-native-evidence — research DFT left the netlist unchanged AND the implementation
    native power report manifest matches the release candidate → parse it, no EDA rerun.
  standalone-replay — release candidate changed by DFT, or activity/method changed → a gate-level
    power engine would rerun. Stage 0: no live replay engine wired → POWER_ENGINE_UNAVAILABLE
    unless a verified replay report path is supplied.

Engine selection is capability-gated: Genus native flow is the baseline; Joules is selectable
ONLY when the capability manifest's joules.engine_capability_status == 'available' (the on-disk
wrapper returns an Xcelium signature → wrapper-only → unselectable).

Unknown power stays null — NEVER 0. The full-system 18 W is reconciled via scope_budget only.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from datetime import datetime, timezone
from pathlib import Path


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _grab(patterns: list[str], text: str) -> float | None:
    for pat in patterns:
        m = re.search(pat, text, re.IGNORECASE)
        if m:
            try:
                return float(m.group(1))
            except (ValueError, IndexError):
                continue
    return None


def parse_native_power(text: str) -> dict:
    """Parse internal/switching/leakage/total (+ unit) from a Genus report_power body. Missing → None."""
    internal = _grab([r"internal\s+power[^\d-]*([\d.]+)", r"Number of total internal power[^\d]*([\d.]+)"], text)
    switching = _grab([r"(?:net\s+)?switching\s+power[^\d-]*([\d.]+)", r"Number of net switching power[^\d]*([\d.]+)"], text)
    leakage = _grab([r"(?:cell\s+)?leakage\s+power[^\d-]*([\d.]+)", r"Cell leakage power[^\d]*([\d.]+)"], text)
    total = _grab([r"total\s+(?:dynamic\s+)?power[^\d-]*([\d.]+)", r"Total dynamic power[^\d]*([\d.]+)"], text)
    raw_unit = None
    um = re.search(r"power\s+unit\s*[:=]\s*['\"]?(\S+)", text, re.I) or re.search(r"\((mW|uW|W|nW)\)", text)
    if um:
        raw_unit = um.group(1) if um.re.groups >= 1 else um.group(0).strip("()")
    return {"internal": internal, "switching": switching, "leakage": leakage,
            "total": total, "raw_unit": raw_unit}


def _to_mw(value: float | None, unit: str | None) -> float | None:
    """Normalize a native power value to mW. Unknown unit → None (fail-closed, not 0)."""
    if value is None:
        return None
    u = (unit or "").strip().lower()
    if u in ("mw",):
        return value
    if u in ("w",):
        return value * 1000.0
    if u in ("uw",):
        return value / 1000.0
    if u in ("nw",):
        return value / 1_000_000.0
    return None  # unknown unit — keep null


def build_report(*, design: str, flow_id: str, logic_candidate_id: str, release_candidate_id: str,
                 candidate_netlist_sha256: str | None, method: str, execution_mode: str,
                 native_power_report_path: str | None, activity_set: dict | None,
                 power_intent_set: dict | None, scope_budget: dict | None,
                 engine_capability_status: str, engine: str, design_iteration: int = 1) -> dict:
    power_mw = {"internal": None, "switching": None, "leakage": None, "total": None}
    power_raw_unit = None
    failure = None
    status = "passed"
    budget_verdict = "not_evaluable"
    evidence_grade = "vectorless-estimate" if method == "vectorless" else "activity-driven-synthesis"
    activity_block = None

    # 1. Obtain power values
    parsed = None
    if execution_mode == "consume-native-evidence":
        if not native_power_report_path or not Path(native_power_report_path).is_file():
            failure = {"class": "POWER_METHOD", "code": "POWER_REPORT_PARSE_FAILED",
                       "owner": "power"}
            status = "failed"
        else:
            text = Path(native_power_report_path).read_text(errors="replace")
            parsed = parse_native_power(text)
            power_raw_unit = parsed["raw_unit"]
            power_mw = {k: _to_mw(parsed[k], parsed["raw_unit"]) for k in ("internal", "switching", "leakage", "total")}
    else:  # standalone-replay
        # Stage 0: no live replay engine wired. A verified replay report path may be supplied
        # as native_power_report_path; otherwise fail-closed POWER_ENGINE_UNAVAILABLE.
        if native_power_report_path and Path(native_power_report_path).is_file():
            text = Path(native_power_report_path).read_text(errors="replace")
            parsed = parse_native_power(text)
            power_raw_unit = parsed["raw_unit"]
            power_mw = {k: _to_mw(parsed[k], parsed["raw_unit"]) for k in ("internal", "switching", "leakage", "total")}
        else:
            failure = {"class": "POWER_METHOD", "code": "POWER_ENGINE_UNAVAILABLE",
                       "owner": "environment"}
            status = "failed"

    # 2. Activity rules
    if method == "activity-driven":
        if not activity_set:
            failure = {"class": "POWER_METHOD", "code": "POWER_ACTIVITY_MISSING", "owner": "verification/workload"}
            status = "failed"
        else:
            mapping_ok = activity_set.get("scope_mapping_ok")
            cov = activity_set.get("coverage_pct")
            if mapping_ok is False:
                failure = {"class": "POWER_METHOD", "code": "POWER_ACTIVITY_MAPPING_FAILED", "owner": "power"}
                status = "failed"
            elif isinstance(cov, (int, float)) and cov < 90:
                failure = {"class": "POWER_METHOD", "code": "POWER_COVERAGE_INSUFFICIENT", "owner": "verification/workload"}
                status = "failed"
            activity_block = {"format": activity_set.get("format", "VCD"),
                              "workload_id": activity_set.get("workload_id"),
                              "scope_mapping_ok": mapping_ok,
                              "coverage_pct": cov, "window": activity_set.get("window")}
    else:  # vectorless — explicit assumptions, no activity file
        activity_block = {"format": "vectorless", "workload_id": None,
                          "scope_mapping_ok": None, "coverage_pct": None, "window": None}

    # 3. Scope-budget reconciliation
    reconciled = (scope_budget or {}).get("reconciliation_status")
    if reconciled != "comparable":
        budget_verdict = "not_evaluable"
    elif power_mw["total"] is None:
        budget_verdict = "not_evaluable"
    else:
        limit = (scope_budget or {}).get("synth_scope_limit_mw")
        if limit is None:
            budget_verdict = "advisory"
        elif power_mw["total"] <= limit:
            budget_verdict = "pass"
        else:
            budget_verdict = "fail"
            if status != "failed":
                failure = {"class": "POWER_QOR", "code": "POWER_BUDGET_MISS", "owner": "coordinator"}
                status = "failed"

    if status == "failed" and parsed and power_mw["total"] is None and failure and failure["code"] not in ("POWER_BUDGET_MISS",):
        # parse/engine/activity failure → verdict stays not_evaluable (not a comparable miss)
        budget_verdict = "not_evaluable"

    power_closed = (method == "activity-driven" and budget_verdict == "pass" and status == "passed")

    metrics = {
        "method": method, "execution_mode": execution_mode, "engine": engine,
        "engine_capability_status": engine_capability_status,
        "power_mw": power_mw, "power_raw_unit": power_raw_unit,
        "activity": activity_block,
        "scope_budget": {"budget_id": (scope_budget or {}).get("budget_id"),
                         "included_hierarchy": (scope_budget or {}).get("included_hierarchy", []),
                         "excluded_blackboxes": (scope_budget or {}).get("excluded_blackboxes", []),
                         "limit_mw": (scope_budget or {}).get("synth_scope_limit_mw"),
                         "full_system_reconciliation": (scope_budget or {}).get("full_system_target_w")},
        "budget_verdict": budget_verdict, "evidence_grade": evidence_grade,
        "power_closed": power_closed,
    }

    manifest_hash = hashlib.sha256(json.dumps(metrics, sort_keys=True).encode()).hexdigest()[:16]
    report = {
        "schema_version": "1.0", "artifact_type": "synth_power_report", "design_name": design,
        "flow_id": flow_id, "stage": "power", "status": status, "evidence_grade": evidence_grade,
        "candidate": {"logic_candidate_id": logic_candidate_id,
                      "release_candidate_id": release_candidate_id,
                      "candidate_netlist_sha256": candidate_netlist_sha256,
                      "candidate_build_id": None},
        "engine": {"requested": engine, "actual": engine, "version": None, "capability_probe_id": manifest_hash},
        "provenance": {"rtl_set_id": None, "constraint_set_id": None,
                       "library_set_id": None, "physical_context_set_id": None,
                       "power_intent_set_id": (power_intent_set or {}).get("power_intent_set_id"),
                       "activity_set_id": (activity_set or {}).get("activity_set_id"),
                       "dft_set_id": None},
        "inputs": [], "outputs": [], "metrics": metrics,
        "attempt": {"stage_attempt": 1, "design_iteration": design_iteration},
        "failure": failure or {"class": None, "code": None, "owner": None},
        "change_request": None, "lesson_candidates": [], "run_manifest": None, "built_at": _now(),
    }
    return report


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis power evaluator → synth_power_report.json.")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", required=True)
    ap.add_argument("--logic-candidate-id", required=True)
    ap.add_argument("--release-candidate-id", required=True)
    ap.add_argument("--candidate-netlist-sha", default=None)
    ap.add_argument("--method", required=True, choices=["vectorless", "activity-driven"])
    ap.add_argument("--execution-mode", required=True, choices=["consume-native-evidence", "standalone-replay"])
    ap.add_argument("--native-power-report", default=None)
    ap.add_argument("--activity-set-json", default=None)
    ap.add_argument("--power-intent-set-json", default=None)
    ap.add_argument("--scope-budget-json", default=None)
    ap.add_argument("--engine", default="genus", choices=["genus", "joules"])
    ap.add_argument("--engine-capability-status", default="available")
    ap.add_argument("--design-iteration", type=int, default=1)
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    if args.engine == "joules" and args.engine_capability_status != "available":
        print(json.dumps({"error": "POWER_ENGINE_UNAVAILABLE",
                          "detail": f"joules engine_capability_status={args.engine_capability_status} — wrapper-only; unselectable without capability smoke"},
                         indent=2))
        return 1

    def _load(p):
        return json.loads(Path(p).read_text()) if p and Path(p).is_file() else None

    report = build_report(
        design=args.design, flow_id=args.flow_id, logic_candidate_id=args.logic_candidate_id,
        release_candidate_id=args.release_candidate_id, candidate_netlist_sha256=args.candidate_netlist_sha,
        method=args.method, execution_mode=args.execution_mode,
        native_power_report_path=args.native_power_report,
        activity_set=_load(args.activity_set_json), power_intent_set=_load(args.power_intent_set_json),
        scope_budget=_load(args.scope_budget_json), engine_capability_status=args.engine_capability_status,
        engine=args.engine, design_iteration=args.design_iteration)
    out = Path(args.out) if args.out else Path("designs") / args.design / "synthesis" / "power" / "synth_power_report.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
