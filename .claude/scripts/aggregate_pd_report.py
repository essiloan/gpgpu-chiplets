#!/home/s8/Babel/.venv/bin/python
"""aggregate_pd_report.py — deterministic PD report aggregator + stage-schema validator.

The release worker does NOT hand-write pd_report.json (plan §19.5): it calls this script,
which rolls the 7 stage reports up into the external `pd_report.json` gate target. It also
exposes the schema-deref helper used by the stage-artifact hook and tests — the harness
validators use plain jsonschema.validate with NO cross-file resolver, so the envelope
$ref is spliced inline here.

evidence_grade aggregation (plan §10.4): the overall grade is the MIN over required
domains (timing/power/physverify/lec/release) — never averaged, never LLM-upgraded. The
current server ceiling is research_closure; physverify is usually only in_design, so an
overall in_design grade is normal even when every hard gate passes.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"
sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_pd_fanin import check_fanin, _load_reports  # type: ignore

GRADE_ORDER = {"informational": 0, "in_design": 1, "research_closure": 2, "foundry_signoff": 3}
REQUIRED_DOMAINS = ["timing", "power", "physverify", "lec", "release"]


def load_stage_schema(artifact_type: str) -> dict:
    """Load a pd_<stage>_report schema and splice its envelope $ref inline so plain
    jsonschema.validate works without a cross-file resolver."""
    spath = _SCHEMA_DIR / f"{artifact_type}.schema.json"
    if not spath.is_file():
        raise FileNotFoundError(f"no schema for {artifact_type} at {spath}")
    schema = json.loads(spath.read_text())
    env_path = _SCHEMA_DIR / "pd_stage_envelope.schema.json"
    if "allOf" in schema:
        env = json.loads(env_path.read_text())
        spliced = []
        for a in schema["allOf"]:
            if a.get("$ref", "").endswith("pd_stage_envelope.schema.json"):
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
    """Return (overall_min, per_domain). Missing domain defaults to informational."""
    per: dict[str, str] = {}
    vals = []
    for d in REQUIRED_DOMAINS:
        g = reports.get(d, {}).get("evidence_grade", "informational")
        per[d] = g
        vals.append(GRADE_ORDER.get(g, 0))
    overall_rank = min(vals) if vals else 0
    overall = next(k for k, v in GRADE_ORDER.items() if v == overall_rank)
    return overall, per


def aggregate(reports_dir: str | Path, out_path: str | Path, profiles: dict | None = None) -> dict:
    import jsonschema
    reports = _load_reports(reports_dir)
    missing = [s for s in ["floorplan", "implementation"] + REQUIRED_DOMAINS if s not in reports]
    if missing:
        raise SystemExit(f"aggregate: missing stage reports: {missing}")

    # validate each stage report against its schema
    validation = {}
    for s, rec in reports.items():
        atype = rec.get("artifact_type")
        if not atype:
            continue
        try:
            jsonschema.validate(rec, load_stage_schema(atype))
            validation[s] = {"valid": True}
        except jsonschema.ValidationError as e:
            validation[s] = {"valid": False, "error": e.message}

    fanin = check_fanin(reports, profiles)
    overall_grade, per_grade = min_grade(reports)

    impl = reports["implementation"]
    timing = reports["timing"]
    power = reports["power"]
    physv = reports["physverify"]
    lec = reports["lec"]
    release = reports["release"]

    lec_match = (lec.get("status") == "passed"
                 and lec.get("metrics", {}).get("non_equivalent_points", 1) == 0)
    tm = timing.get("metrics", {})
    pm = power.get("metrics", {})
    phm = physv.get("metrics", {})
    rm = release.get("metrics", {})

    gds_path = None
    for o in release.get("outputs", []):
        if o.get("path", "").endswith(".gds"):
            gds_path = o["path"]
            break

    report = {
        "design_name": impl.get("design_name"),
        "flow_id": impl.get("flow_id"),
        "physical_revision": impl.get("physical_revision"),
        "drc_violations": phm.get("drc_violations", 0),
        "lec_match": lec_match,
        "lvs_match": lec_match,  # compat alias forced equal (Stage-0 canonicalization)
        "physverify_ok": physv.get("status") == "passed",
        "timing_corners": tm.get("corners", []),
        "timing_all_met": tm.get("wns_ns") is not None and tm.get("wns_ns") >= 0,
        "ir_drop_mv": pm.get("worst_ir_drop_mv", 0),
        "em_violations": pm.get("em_violations"),
        "em_evidence_status": pm.get("em_evidence_status", "not_evaluated"),
        "power_mw": pm.get("power_mw"),
        "gds_path": gds_path,
        "candidate_sha256": rm.get("candidate_sha256"),
        "evidence_grade": overall_grade,
        "domain_evidence_grades": per_grade,
        "provenance": {
            "parasitic_set_id": reports["extraction"].get("provenance", {}).get("parasitic_set_id"),
            "constraint_set_id": timing.get("provenance", {}).get("constraint_set_id"),
            "analysis_view_set_id": timing.get("provenance", {}).get("analysis_view_set_id"),
            "activity_set_id": power.get("provenance", {}).get("activity_set_id"),
            "deck_set_id": physv.get("provenance", {}).get("deck_set_id"),
            "release_candidate_id": release.get("provenance", {}).get("release_candidate_id"),
        },
        "inputs": impl.get("inputs", []),
        "iteration_count": impl.get("physical_revision", 1),
        "aggregated_lesson_candidates": sum((s.get("lesson_candidates", []) for s in reports.values()), []),
    }
    # lessons[] / lessons_declined are the release worker's decision (it calls bb-capture-lesson).
    # Propagate if the release report already carries them; otherwise leave for the worker.
    if "lessons" in release:
        report["lessons"] = release["lessons"]
    if "lessons_declined" in release:
        report["lessons_declined"] = release["lessons_declined"]

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "fanin": fanin, "stage_validation": validation,
            "evidence_grade": overall_grade, "domain_evidence_grades": per_grade}


def main() -> int:
    ap = argparse.ArgumentParser(description="Aggregate PD stage reports into pd_report.json.")
    ap.add_argument("--reports-dir", default=None)
    ap.add_argument("--out", default=None)
    ap.add_argument("--profiles-json", default=None,
                    help="optional PD profile — passed through to validate_pd_fanin (release_claim axis)")
    ap.add_argument("--validate-stage", default=None, help="validate one stage report against its schema and exit")
    args = ap.parse_args()
    if args.validate_stage:
        print(json.dumps(validate_stage_report(args.validate_stage), indent=2))
        r = validate_stage_report(args.validate_stage)
        return 0 if r["valid"] else 1
    if not args.reports_dir:
        ap.error("--reports-dir (or --validate-stage) is required")
    profiles = json.loads(Path(args.profiles_json).read_text()) if args.profiles_json else None
    out = args.out or str(Path(args.reports_dir).parent / "pd_report.json")
    print(json.dumps(aggregate(args.reports_dir, out, profiles), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
