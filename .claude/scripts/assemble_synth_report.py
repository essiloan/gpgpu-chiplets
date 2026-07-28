#!/home/s8/Babel/.venv/bin/python
"""assemble_synth_report.py — deterministic synthesis report aggregator + stage-schema validator.

The release worker does NOT hand-write synth_report.json (refactor plan §4.4/§19.5): it
calls this script, which rolls the 8 stage reports up into the external synth_report.json
gate target. It also exposes the schema-deref helper used by the stage-artifact hook and
tests — harness validators use plain jsonschema.validate with NO cross-file resolver, so
the envelope $ref is spliced inline here.

Rules:
  - any stage with status != passed (incl. partial/stale) → refuse aggregation;
  - partial==true NEVER reaches a final report;
  - evidence_grade = MIN over required domains (synth grade order), never averaged/LLM-upgraded;
  - setup/hold are extracted per view (no longer conflated);
  - power total stays null when unknown (never 0); power_closed follows the method;
  - candidate identity + canonical hashes come from the release report + fan-in.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"
sys.path.insert(0, str(Path(__file__).resolve().parent))
from synth_fanin import check_fanin, _load_reports  # type: ignore

# architecture-only < vectorless-estimate < activity-driven-synthesis < tool-executed < research-qualified < production-qualified
GRADE_ORDER = {"architecture-only": 0, "vectorless-estimate": 1, "activity-driven-synthesis": 2,
               "tool-executed": 3, "research-qualified": 4, "production-qualified": 5}
REQUIRED_DOMAINS = ["implementation", "equivalence", "timing", "power", "dft"]


def load_stage_schema(artifact_type: str) -> dict:
    """Load a synth_<stage>_report schema and splice its envelope $ref inline so plain
    jsonschema.validate works without a cross-file resolver (mirrors aggregate_pd_report)."""
    spath = _SCHEMA_DIR / f"{artifact_type}.schema.json"
    if not spath.is_file():
        raise FileNotFoundError(f"no schema for {artifact_type} at {spath}")
    schema = json.loads(spath.read_text())
    env_path = _SCHEMA_DIR / "synth_stage_envelope.schema.json"
    if "allOf" in schema:
        env = json.loads(env_path.read_text())
        spliced = []
        for a in schema["allOf"]:
            if a.get("$ref", "").endswith("synth_stage_envelope.schema.json"):
                spliced.append(env)
            else:
                spliced.append(a)
        schema["allOf"] = spliced
    return schema


def validate_stage_report(path: str | Path) -> dict:
    """Load + schema-validate one stage report. Returns {valid, artifact_type, errors}."""
    import jsonschema
    rec = json.loads(Path(path).read_text())
    atype = rec.get("artifact_type")
    if not atype:
        return {"valid": False, "error": "missing artifact_type"}
    try:
        schema = load_stage_schema(atype)
    except FileNotFoundError as e:
        return {"valid": False, "error": str(e)}
    try:
        jsonschema.validate(rec, schema)
    except jsonschema.ValidationError as e:
        return {"valid": False, "artifact_type": atype, "error": e.message, "path": list(e.absolute_path)}
    return {"valid": True, "artifact_type": atype, "stage": rec.get("stage")}


def min_grade(reports: dict[str, dict]) -> tuple[str, dict[str, str]]:
    """Return (overall_min, per_domain). Missing domain defaults to architecture-only."""
    per: dict[str, str] = {}
    vals = []
    for d in REQUIRED_DOMAINS:
        g = reports.get(d, {}).get("evidence_grade", "architecture-only")
        per[d] = g
        vals.append(GRADE_ORDER.get(g, 0))
    overall_rank = min(vals) if vals else 0
    overall = next(k for k, v in GRADE_ORDER.items() if v == overall_rank)
    return overall, per


def _g(report: dict, *path, default=None):
    cur = report
    for k in path:
        if not isinstance(cur, dict):
            return default
        cur = cur.get(k)
    return cur if cur is not None else default


def aggregate(reports_dir: str | Path, out_path: str | Path, profiles: dict | None = None) -> dict:
    import jsonschema
    reports = _load_reports(reports_dir)
    # release is OPTIONAL — it's produced AFTER assemble (fan-in → assemble → promote → release
    # report). assemble rolls up the 7 domain stages; canonical outputs come from the release
    # report when present (post-promote re-run) or from impl otherwise.
    domain_stages = ["constraints", "cdc", "implementation", "dft", "equivalence", "timing", "power"]
    missing = [s for s in domain_stages if s not in reports]
    if missing:
        raise SystemExit(f"assemble: missing stage reports: {missing}")

    # validate each stage report against its schema
    validation: dict[str, dict] = {}
    for s, rec in reports.items():
        atype = rec.get("artifact_type")
        if not atype:
            continue
        try:
            jsonschema.validate(rec, load_stage_schema(atype))
            validation[s] = {"valid": True}
        except jsonschema.ValidationError as e:
            validation[s] = {"valid": False, "error": e.message}

    # refuse any non-passed/partial stage
    bad = {s: reports[s].get("status") for s in reports if reports[s].get("status") != "passed"}
    if bad:
        raise SystemExit(f"assemble: refusing non-passed stages (partial/stale never reach final): {bad}")

    fanin = check_fanin(reports, profiles)

    impl = reports["implementation"]
    tim = reports["timing"]
    pw = reports["power"]
    dft = reports["dft"]
    lec = reports["equivalence"]
    cdc = reports["cdc"]
    rel = reports.get("release", {})          # optional — produced after assemble/promote

    # timing: worst setup view → top-level wns/tns; per-corner rows carry hold sub-evidence
    views = _g(tim, "metrics", "views") or []
    corners = []
    worst_setup_wns = None
    worst_setup_tns = None
    hold_complete = True
    for v in views:
        s = v.get("setup", {}) or {}
        h = v.get("hold", {}) or {}
        sw = s.get("wns_ns")
        if isinstance(sw, (int, float)) and (worst_setup_wns is None or sw < worst_setup_wns):
            worst_setup_wns = sw
            worst_setup_tns = s.get("tns_ns")
        h_ok = h.get("parse_ok") is True
        if not h_ok:
            hold_complete = False
        hw = h.get("wns_ns")
        hold_met = (hw is None) or (isinstance(hw, (int, float)) and hw >= 0)
        corners.append({"corner": v.get("corner"), "mode": v.get("mode"),
                        "wns_ns": sw if isinstance(sw, (int, float)) else 0.0,
                        "tns_ns": s.get("tns_ns") if isinstance(s.get("tns_ns"), (int, float)) else 0.0,
                        "timing_met": (isinstance(sw, (int, float)) and sw >= 0 and hold_met),
                        "hold": {"wns_ns": hw, "tns_ns": h.get("tns_ns"),
                                 "violating_paths": h.get("violating_paths"), "parse_ok": h.get("parse_ok", False)}})
    top_wns = worst_setup_wns if worst_setup_wns is not None else 0.0
    top_tns = worst_setup_tns if worst_setup_tns is not None else 0.0

    overall_grade, per_grade = min_grade(reports)

    pm = pw.get("metrics", {})
    relm = rel.get("metrics", {}) if rel else {}
    candidate = {
        "logic_candidate_id": _g(impl, "candidate", "logic_candidate_id"),
        "release_candidate_id": _g(rel, "candidate", "release_candidate_id") or _g(impl, "candidate", "release_candidate_id"),
        "netlist_sha256": relm.get("candidate_sha256") or _g(impl, "metrics", "netlist_sha256"),
        "candidate_build_id": _g(impl, "candidate", "candidate_build_id"),
    }

    report = {
        "schema_version": "1.1",
        "design_name": impl.get("design_name"),
        "top_module": _g(impl, "metrics", "top_module") or impl.get("design_name"),
        "flow_id": impl.get("flow_id"),
        "netlist": next((o["path"] for o in rel.get("outputs", []) if o.get("path", "").endswith(".v")), None),
        "wns_ns": top_wns,
        "tns_ns": top_tns,
        "timing_met": all(c.get("timing_met") is True for c in corners) if corners else False,
        "timing_unit_normalized": _g(tim, "metrics", "timing_unit_normalized"),
        "timing_unit_native": _g(tim, "metrics", "timing_unit_native"),
        "hold_separated": hold_complete,
        "area_um2": _g(impl, "metrics", "area_um2") or 0.0,
        "cell_count": _g(impl, "metrics", "cell_count") or 0,
        "cdc_clean": bool(_g(cdc, "metrics", "cdc_clean")),
        "rdc_clean": _g(cdc, "metrics", "rdc_clean"),
        "lec_match": bool(_g(lec, "metrics", "match")),
        "corners": corners,
        "unconstrained_paths": {"count": _g(tim, "metrics", "unconstrained_paths", default=0),
                                "unexplained": _g(tim, "metrics", "unconstrained_paths", default=0)},
        "candidate": candidate,
        "power": {"method": pm.get("method"), "total_mw": _g(pm, "power_mw", "total"),
                  "evidence_grade": pm.get("evidence_grade"), "budget_verdict": pm.get("budget_verdict"),
                  "power_closed": pm.get("power_closed"), "scope_budget_id": _g(pm, "scope_budget", "budget_id")},
        "dft": {"profile": dft.get("metrics", {}).get("mode"),
                "engine_status": dft.get("metrics", {}).get("engine_status"),
                "manufacturing_test_claim": dft.get("metrics", {}).get("manufacturing_test_claim")},
        "partial": False,
        "evidence_grade": overall_grade,
        "domain_evidence_grades": per_grade,
        "synth_engine": "genus",
        "ple_enabled": (_g(impl, "metrics", "ple", "status") == "engaged"),
        "iteration_count": int(impl.get("attempt", {}).get("design_iteration", 1) or 1),
        "outputs": rel.get("outputs", []),
        "inputs": impl.get("inputs", []),
    }
    if "lessons" in rel:
        report["lessons"] = rel["lessons"]
    if "lessons_declined" in rel:
        report["lessons_declined"] = rel["lessons_declined"]
    # lessons fallback: aggregator itself never fabricates a lesson; if neither present,
    # the lesson_captured gate predicate will require the release worker to supply one.

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "fanin": fanin, "stage_validation": validation,
            "evidence_grade": overall_grade, "domain_evidence_grades": per_grade}


def main() -> int:
    ap = argparse.ArgumentParser(description="Aggregate synthesis stage reports into synth_report.json.")
    ap.add_argument("--reports-dir", default=None)
    ap.add_argument("--out", default=None)
    ap.add_argument("--profiles-json", default=None)
    ap.add_argument("--validate-stage", default=None, help="validate one stage report against its schema and exit")
    args = ap.parse_args()
    if args.validate_stage:
        r = validate_stage_report(args.validate_stage)
        print(json.dumps(r, indent=2))
        return 0 if r["valid"] else 1
    if not args.reports_dir:
        ap.error("--reports-dir (or --validate-stage) is required")
    profiles = None
    if args.profiles_json:
        try:
            profiles = json.loads(Path(args.profiles_json).read_text())
        except Exception:  # noqa: BLE001
            profiles = None
    out = args.out or str(Path(args.reports_dir).parent / "synth_report.json")
    print(json.dumps(aggregate(args.reports_dir, out, profiles), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
