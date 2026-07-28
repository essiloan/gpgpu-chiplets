#!/home/s8/Babel/.venv/bin/python
"""assemble_rtl_report.py — deterministic RTL artifact aggregator + stage-schema validator.

The release worker does NOT hand-write rtl_artifact.json (mirrors assemble_synth_report.py):
it calls this script, which rolls the per-stage reports (contract / implementation /
integration / static / review [/ release]) up into the external rtl_artifact.json handoff
target (schema_version 2.0.0).

CRITICAL — lint_clean is DERIVED here, deterministically, and NEVER taken from an LLM:

    lint_clean = (static.compile_elab == pass)
             AND (the required superlint profile axis == pass)
             AND (review has NO blocking finding)
             AND (no gating stage reported tool_error/partial/unknown)

Any tool_error/partial/unknown in a gating stage → lint_clean = false. evidence_grade is
the MIN over the contributing stages (never averaged, never LLM-upgraded). The output is
validated against rtl_artifact.schema.json (fail-closed).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_rtl_fanin import check_fanin, _load_reports  # type: ignore

# ORDERED evidence-grade ladder (rtl_stage_envelope): lowest to highest. MIN-aggregated.
GRADE_ORDER = {"regex-advisory": 0, "syntax-style": 1, "compile-elaborated": 2,
               "superlint-structural": 3, "superlint-formal": 4}
# Gating stages whose typed status contributes to lint_clean + evidence_grade.
GATING_STAGES = ["contract", "implementation", "integration", "static", "review"]
NON_PASS = {"tool_error", "partial", "unknown", "fail", "not_run"}


def load_stage_schema(artifact_type: str) -> dict:
    """Load a rtl_<stage>_report schema. The RTL stage reports INLINE the envelope shape
    (no $ref — draft-07 additionalProperties:false forbids allOf composition), so no
    envelope splice is needed (unlike synth). Mirrors assemble_synth_report.load_stage_schema
    for the interface, minus the splice."""
    spath = _SCHEMA_DIR / f"{artifact_type}.schema.json"
    if not spath.is_file():
        raise FileNotFoundError(f"no schema for {artifact_type} at {spath}")
    return json.loads(spath.read_text())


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
        jsonschema.Draft7Validator(schema).validate(rec)
    except jsonschema.ValidationError as e:
        return {"valid": False, "artifact_type": atype, "error": e.message, "path": list(e.absolute_path)}
    return {"valid": True, "artifact_type": atype, "stage": rec.get("stage")}


def _g(report: dict, *path, default=None):
    cur = report
    for k in path:
        if not isinstance(cur, dict):
            return default
        cur = cur.get(k)
    return cur if cur is not None else default


def _int(val, default=0):
    """Fail-closed integer coercion. A malformed report field (dict/list/None/
    non-numeric) must never crash the deterministic assembler with TypeError —
    it collapses to `default` so the pipeline stays auditable and fails closed."""
    if isinstance(val, bool):
        return int(val)
    if isinstance(val, int):
        return val
    try:
        return int(val)
    except (TypeError, ValueError):
        return default


def _waiver_is_externally_authorized(w) -> bool:
    """A tool-exit waiver may discharge an rc-mismatch ONLY when it references an EXTERNAL,
    auditable ledger entry — never a self-asserted `authorized: true`. Same non-self-grantable
    shape the coverage gate enforces (_gate_common.gate_runner._waiver_is_externally_authorized):
    waiver_id + approver (NOT the report author) + expires_at + scope. A bare
    {"authorized": true} or a prose 'waived' count FAILS this shape and does NOT discharge the
    mismatch. Pure-dict shape check; ledger resolution/expiry is a release-time concern."""
    if not isinstance(w, dict):
        return False
    if w.get("authorized") is not True:
        return False
    for f in ("waiver_id", "approver", "expires_at"):
        if not str(w.get(f, "")).strip():
            return False
    if not isinstance(w.get("scope"), dict):
        return False
    return True


def tool_verdict_ok(static: dict) -> tuple[bool, dict]:
    """TYPED tool-exit verdict (HV-MIRROR-01 §3). Distinct from runner execution and from the
    aggregate compile_elab summary: it audits each gating tool_evidence entry's OWN exit code
    against its expected code, plus the declared tool verdict, and refuses to let a hand-set
    `status:"pass"` paper over a real tool failure.

    A tool_evidence entry is a TOOL-VERDICT FAIL when, after execution completed (not a runner
    crash), EITHER:
      * exit_code is present and != expect_rc (default expected 0), OR
      * status in {fail, tool_error, unknown} or declared_typed_status in {fail, tool_error, unknown},
    UNLESS an externally-authorized `waiver` (ledger-backed shape) discharges THAT entry.

    Returns (ok, trace). `ok` is False if any gating entry fails undischarged. A prose 'waived'
    integer count is NOT a discharge — only a structured external waiver is. This closes
    RTLDEF-VER-009: rc=5, expect_rc=0, declared_typed_status=unknown, status hand-set to 'pass',
    waived:20 with no ledger waiver → tool_verdict_ok=false → lint_clean=false."""
    te_raw = _g(static, "tool_evidence") or {}
    entries = te_raw.values() if isinstance(te_raw, dict) else (te_raw if isinstance(te_raw, list) else [])
    bad: list[dict] = []
    n = 0
    for te in entries:
        if not isinstance(te, dict):
            continue
        n += 1
        tool = te.get("tool")
        exit_code = te.get("exit_code")
        expect_rc = te.get("expect_rc", 0)  # additive field; default expected success
        status = (te.get("status") or "").lower()
        declared = (te.get("declared_typed_status") or "").lower()
        rc_mismatch = (exit_code is not None and expect_rc is not None
                       and _int(exit_code, 0) != _int(expect_rc, 0))
        verdict_bad = (status in NON_PASS) or (declared in NON_PASS)
        if not (rc_mismatch or verdict_bad):
            continue
        # A failing entry may be discharged ONLY by an externally-authorized waiver.
        if _waiver_is_externally_authorized(te.get("waiver")):
            continue
        bad.append({
            "tool": tool, "exit_code": exit_code, "expect_rc": expect_rc,
            "status": status or None, "declared_typed_status": declared or None,
            "rc_mismatch": rc_mismatch, "verdict_bad": verdict_bad,
            "reason": "rc != expect_rc and/or non-pass verdict, no externally-authorized waiver",
        })
    return (len(bad) == 0), {"entries_examined": n, "undischarged_failures": bad}


def min_grade(reports: dict[str, dict]) -> tuple[str, dict[str, str]]:
    """Return (overall_min, per_stage). Only the lint/compile evaluator stages contribute to
    the MIN — non-lint stages (contract, implementation, review) legitimately have no
    MEANINGFUL evidence_grade and MUST NOT pin the MIN (a contract report never compiles, so
    its ceiling is syntax-style(1); counting it would drag the MIN below the compile-elaborated
    floor regardless of clean static evidence). Restrict to the stages whose grade reflects
    real tool depth, matching validate_rtl_fanin.py exactly. per[] still records every stage's
    grade for transparency; only the contributing set feeds the MIN."""
    grade_contributing = ("integration", "static", "release")
    per: dict[str, str] = {}
    vals = []
    for s in GATING_STAGES:
        g = reports.get(s, {}).get("evidence_grade")
        per[s] = g or "N/A"
        if g and s in grade_contributing:  # only lint/compile evaluators affect the MIN
            vals.append(GRADE_ORDER.get(g, 0))
    overall_rank = min(vals) if vals else 0
    overall = next(k for k, v in GRADE_ORDER.items() if v == overall_rank)
    return overall, per


def derive_lint_clean(reports: dict[str, dict], profile: dict | None) -> tuple[bool, dict]:
    """DETERMINISTIC lint_clean derivation — the single source of truth. Returns
    (lint_clean, trace) where trace records every predicate for auditability.

    lint_clean = (static.compile_elab == pass)
             AND (required superlint axis == pass, per profile)
             AND (review blocking_findings == 0)
             AND (no gating stage status in {tool_error,partial,unknown,fail,not_run}).
    """
    static = reports.get("static", {})
    review = reports.get("review", {})

    # Predicate 1: integrated-top compile/elaboration passed.
    # Try multiple shapes the static report may use:
    #   shape A: static_status.compile_elab  (legacy summary field)
    #   shape B: compile_elab               (direct flat field)
    #   shape C: stages.compile_elaborated.status  (current rtl_static_report.json shape)
    compile_elab = (_g(static, "static_status", "compile_elab")
                    or _g(static, "compile_elab")
                    or _g(static, "stages", "compile_elaborated", "status"))
    # Fall back to per-tool evidence if the summary field is absent: an elaboration tool
    # (iverilog/verilator/xrun) entry with status==pass. tool_evidence may be a list of
    # dicts OR a dict keyed by tool name — handle both.
    if compile_elab is None:
        te_raw = _g(static, "tool_evidence") or {}
        te_iter = te_raw.values() if isinstance(te_raw, dict) else (te_raw if isinstance(te_raw, list) else [])
        for te in te_iter:
            if isinstance(te, dict) and te.get("tool") in ("iverilog", "verilator", "xrun") and te.get("status") == "pass":
                compile_elab = "pass"
                break
    compile_ok = (compile_elab == "pass")

    # Predicate 2: required superlint axis. The profile.superlint axis says which caliber is
    # REQUIRED; 'disabled' means no superlint gate (predicate vacuously true), 'structural'
    # and 'formal' both require the superlint verdict to be pass.
    superlint_axis = (profile or {}).get("superlint", "structural")
    superlint_status = _g(static, "static_status", "superlint") or _g(static, "superlint")
    if superlint_axis == "disabled":
        superlint_ok = True
    else:
        superlint_ok = (superlint_status == "pass")

    # Predicate 3: no blocking review finding.
    review_blocking = _g(review, "review_status", "blocking_findings")
    if review_blocking is None:
        # count from the findings array
        review_blocking = sum(1 for f in (_g(review, "findings", default=[]) or [])
                              if f.get("blocking") is True)
    no_blocking = (_int(review_blocking) == 0)

    # Predicate 4: no gating stage reported a non-pass typed status.
    # Accept either "status" or "typed_status" field (different report shapes use different names).
    # For review reports the top-level "verdict" field (PASS/FAIL) is the authoritative signal.
    def _stage_status(s: str) -> str | None:
        r = reports.get(s, {})
        # prefer explicit status > typed_status > verdict (review) — normalise to lowercase.
        raw = r.get("status") or r.get("typed_status")
        if raw is None and s == "review":
            v = r.get("verdict")
            if isinstance(v, str):
                raw = "pass" if v.upper() == "PASS" else v.lower()
        return raw.lower() if isinstance(raw, str) else raw

    non_pass = {s: _stage_status(s) for s in GATING_STAGES
                if _stage_status(s) in NON_PASS or s not in reports}
    all_gating_pass = not non_pass

    # Predicate 5: typed tool-exit verdict (HV-MIRROR-01 §3). Even when the static summary says
    # compile_elab==pass, an individual gating tool that exited rc != expect_rc (or declared a
    # non-pass verdict) with NO externally-authorized waiver must force lint_clean=false. This is
    # what a hand-set tool_evidence[].status="pass" + prose "waived" count previously bypassed.
    tv_ok, tv_trace = tool_verdict_ok(static)

    lint_clean = bool(compile_ok and superlint_ok and no_blocking and all_gating_pass and tv_ok)
    trace = {
        "compile_elab_pass": compile_ok,
        "compile_elab_value": compile_elab,
        "superlint_required_axis": superlint_axis,
        "superlint_pass": superlint_ok,
        "superlint_value": superlint_status,
        "review_blocking_findings": _int(review_blocking),
        "no_blocking_review_finding": no_blocking,
        "gating_stage_status_ok": all_gating_pass,
        "gating_non_pass": non_pass,
        "tool_verdict_ok": tv_ok,
        "tool_verdict_trace": tv_trace,
        "lint_clean": lint_clean,
    }
    return lint_clean, trace


def aggregate(reports_dir: str | Path, out_path: str | Path, profile: dict | None = None,
              *, frozen_expected_digest: str | None = None,
              frozen_actual_digest: str | None = None) -> dict:
    import jsonschema
    reports = _load_reports(reports_dir)

    # Domain stages required to assemble (release is produced AFTER assemble/promote).
    domain_stages = ["contract", "implementation", "integration", "static", "review"]
    missing = [s for s in domain_stages if s not in reports]
    if missing:
        raise SystemExit(f"assemble: missing stage reports: {missing}")

    # Validate each stage report against its schema.
    validation: dict[str, dict] = {}
    for s, rec in reports.items():
        atype = rec.get("artifact_type")
        if not atype:
            continue
        try:
            jsonschema.Draft7Validator(load_stage_schema(atype)).validate(rec)
            validation[s] = {"valid": True}
        except (jsonschema.ValidationError, FileNotFoundError) as e:
            validation[s] = {"valid": False, "error": getattr(e, "message", str(e))}

    fanin = check_fanin(reports, profile)

    contract = reports["contract"]
    impl = reports.get("implementation", {})
    integ = reports["integration"]
    static = reports["static"]
    review = reports["review"]
    rel = reports.get("release", {})

    lint_clean, lint_trace = derive_lint_clean(reports, profile)
    overall_grade, per_grade = min_grade(reports)

    # top_module + file_list + modules come from the integration report / hierarchy.
    top_module = _g(integ, "top_module") or integ.get("design_name") or contract.get("design_name")
    file_list = _g(integ, "file_list_path") or "file_list.f"
    hier = _g(integ, "hierarchy_summary", default={}) or {}
    modules = hier.get("modules")
    if not modules:
        # derive from implementation module_trace (fallback) — always >=1 module for schema.
        seen = []
        for mt in _g(impl, "module_trace", default=[]) or []:
            nm = mt.get("module")
            if nm and nm not in [m["name"] for m in seen]:
                seen.append({"name": nm, "file": f"{nm}.sv"})
        modules = seen or [{"name": top_module, "file": f"{top_module}.sv"}]

    # frozen integrity — prefer explicit CLI digests, else the release report's record.
    fi_expected = frozen_expected_digest if frozen_expected_digest is not None else _g(rel, "frozen_integrity", "expected_digest")
    fi_actual = frozen_actual_digest if frozen_actual_digest is not None else _g(rel, "frozen_integrity", "actual_digest")
    frozen_integrity = {
        "match": bool(fi_expected is not None and fi_expected == fi_actual),
        "expected_digest": fi_expected,
        "actual_digest": fi_actual,
    }

    # outputs/inputs: the release report's promoted outputs when present, else integration outputs.
    outputs = rel.get("promoted_outputs") or rel.get("outputs") or integ.get("outputs") or []
    if not outputs:
        # schema requires minItems 1 — surface the file_list as the minimal output.
        outputs = [{"path": file_list, "sha256": "0" * 64}]
    inputs = contract.get("inputs") or integ.get("inputs") or [{"path": "mas.json", "sha256": "0" * 64}]

    source_sets = []
    for ss in contract.get("source_sets", []) or []:
        sid = ss.get("set_id")
        dig = ss.get("digest") or ss.get("expected_digest")
        if sid and dig:
            source_sets.append({"set_id": sid, "digest": dig})

    artifact = {
        "schema_version": "2.0.0",
        "design_name": contract.get("design_name") or integ.get("design_name"),
        "top_module": top_module,
        "modules": modules,
        "file_list": file_list,
        "lint_clean": lint_clean,
        "rtl_candidate_id": _g(integ, "rtl_candidate_id") or _g(rel, "rtl_candidate_id"),
        "mas_set_id": _g(contract, "input_ids", "mas_set_id"),
        "source_sets": source_sets,
        "clock_reset_domains": contract.get("clock_reset_domains", []) or [],
        "compile_profile_id": _g(contract, "compile_profile_id"),
        "elaborated_top": _g(static, "elaborated_top") or top_module,
        "static_status": {
            "compile_elab": lint_trace["compile_elab_value"] or "unknown",
            "superlint": lint_trace["superlint_value"] or "unknown",
            "blocking_findings": _int(_g(static, "static_status", "blocking_findings", default=0) or 0),
            "tool_verdict_ok": lint_trace["tool_verdict_ok"],
        },
        "review_status": {
            "blocking_findings": lint_trace["review_blocking_findings"],
            "status": review.get("status", "unknown"),
        },
        "frozen_integrity": frozen_integrity,
        "iteration_count": _int(_g(integ, "attempt", "design_iteration", default=0) or 0),
        "downstream_claim_boundary": _g(rel, "downstream_claim_boundary")
        or f"evidence_grade={overall_grade}; superlint gate mode is STRUCTURAL; no formal proof unless superlint-formal",
        "outputs": outputs,
        "inputs": inputs,
    }
    if rel:
        rp = _g(rel, "release_report_path") or None
        if rp:
            artifact["release_report"] = {"path": rp, "sha256": _g(rel, "release_report_sha256", default="0" * 64)}
        if "lessons" in rel:
            # Copy the lesson entries through unchanged. rtl_artifact.schema.json enumerates the
            # STABLE producer vocabulary (bb-capture-lesson frontmatter + handoff record) under
            # additionalProperties:false, so a legitimately-composed entry validates as-is. The
            # assembler's own pre-write schema validation (below) is the fail point that catches a
            # producer vocabulary change at the source — do NOT project/strip fields here (that
            # would discard provenance the worker intentionally records and re-add each run).
            copied = [e for e in rel["lessons"]
                      if isinstance(e, dict) and isinstance(e.get("path"), str) and e["path"]]
            if copied:
                artifact["lessons"] = copied
        if "lessons_declined" in rel:
            artifact["lessons_declined"] = rel["lessons_declined"]

    # Validate the assembled artifact — fail-closed.
    jsonschema.Draft7Validator(json.loads((_SCHEMA_DIR / "rtl_artifact.schema.json").read_text())).validate(artifact)

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(artifact, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "fanin": fanin, "stage_validation": validation,
            "lint_clean": lint_clean, "lint_trace": lint_trace,
            "evidence_grade": overall_grade, "stage_evidence_grades": per_grade}


def main() -> int:
    ap = argparse.ArgumentParser(description="Aggregate RTL stage reports into rtl_artifact.json.")
    ap.add_argument("--reports-dir", default=None)
    ap.add_argument("--out", default=None)
    ap.add_argument("--profile-json", default=None, help="rtl_profile dict (drives the required superlint axis)")
    ap.add_argument("--frozen-expected-digest", default=None)
    ap.add_argument("--frozen-actual-digest", default=None)
    ap.add_argument("--validate-stage", default=None, help="validate one stage report against its schema and exit")
    args = ap.parse_args()
    if args.validate_stage:
        r = validate_stage_report(args.validate_stage)
        print(json.dumps(r, indent=2))
        return 0 if r["valid"] else 1
    if not args.reports_dir:
        ap.error("--reports-dir (or --validate-stage) is required")
    profile = None
    if args.profile_json:
        try:
            profile = json.loads(Path(args.profile_json).read_text())
        except Exception:  # noqa: BLE001
            profile = None
    out = args.out or str(Path(args.reports_dir).parent / "rtl_artifact.json")
    print(json.dumps(aggregate(args.reports_dir, out, profile,
                               frozen_expected_digest=args.frozen_expected_digest,
                               frozen_actual_digest=args.frozen_actual_digest), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
