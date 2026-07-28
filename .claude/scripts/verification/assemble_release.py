#!/home/s8/Babel/.venv/bin/python
"""assemble_release.py — deterministic verification release report aggregator (CANONICAL decision).

bba-guru-verification refactor plan §8.4/§9.1/§12.1/§18.1. The release worker does NOT hand-write
the signoff: it calls this script, which joins every stage's evidence (contract/env/dynamic-fanin/
formal-fanin/coverage-ledger/requirement-closure/waiver) into the ONE artifact the coordinator may
accept — verif_release_report.json.

Five signoff dimensions, each derived EXPLICITLY (never defaulted to pass; a never-evaluated
dimension is not a pass — §18.1). Each is the MIN over its domain evidence, never averaged,
never LLM-upgraded:

    evidence_integrity   fan-in candidate/profile/plan agreement, all stages passed, nothing stale
    dynamic_quality      dynamic fan-in exact-set clean AND every job test_verdict=pass
    formal_quality       must-prove fan-in clean (or pass when the profile does not require formal)
    coverage_quality     per-backend ledger clean (targets met, zero unknown/below-target)
    requirement_closure  every requirement closed in the 8-state model

promotion=accepted ONLY when all five dimensions=pass AND blockers=[].

The report is written to conform to verif_release_report.schema.json (envelope allOf +
metrics{promotion,...dimensions...,blockers,rtl/verif candidate ids}) AND carries the TOP-LEVEL
fields the `verif` gate in _gate_common/gate_runner.py reads verbatim — dimensions{...},
promotion, blockers, candidate{verif_candidate_id,rtl_candidate_id}, formal_required,
formal{ran,must_prove_not_proven}, plus lessons/lessons_declined for the lesson_captured check —
so run_gate("verif", report) passes on a clean release and blocks on any failed dimension.
"""
from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fanin import check_fanin  # type: ignore

_DIMENSIONS = (
    "evidence_integrity", "dynamic_quality", "formal_quality",
    "coverage_quality", "requirement_closure",
)

# test_report.json (compatibility view) required coverage kinds.
_TR_REQUIRED_KINDS = ("functional", "line", "branch", "toggle")


def project_test_report(flow: dict, report: dict) -> tuple[dict | None, list[str]]:
    """Project the deterministic test_report.json COMPATIBILITY VIEW from the accepted release
    report + the coverage ledger carried in the flow (§18.3). Returns (test_report | None, notes).

    Numbers are taken VERBATIM from the coverage ledger rows — never fabricated. The primary
    dynamic backend (from the profile) selects which backend's row supplies each kind; a kind
    measured under only one backend is used as-is. If the release is not accepted, or any of the
    four gate kinds (functional/line/branch/toggle) is unknown/absent/ambiguous, NO test_report
    is emitted (None) with a reason — an unmeasured metric must never become a fabricated 0/100.
    """
    notes: list[str] = []
    if report.get("promotion") != "accepted":
        return None, ["release not accepted — no compatibility view projected"]

    profile = flow.get("profile", {}) or {}
    primary_backend = profile.get("primary_dynamic_backend") or profile.get("primary_backend")
    ledger = ((flow.get("coverage", {}) or {}).get("ledger", {}) or {})
    rows = ledger.get("metrics", []) or []

    by_kind: dict[str, dict[str, float]] = {}
    for r in rows:
        k, b, v = r.get("kind"), r.get("backend"), r.get("value_pct")
        if k is None or b is None or v is None:
            continue
        by_kind.setdefault(k, {})[b] = v

    def _pick(kind: str) -> float | None:
        backends = by_kind.get(kind, {})
        if not backends:
            return None
        if primary_backend and primary_backend in backends:
            return backends[primary_backend]
        if len(backends) == 1:
            return next(iter(backends.values()))
        notes.append(f"{kind}: multiple backends {sorted(backends)} and no primary match — omitted")
        return None

    picked = {k: _pick(k) for k in _TR_REQUIRED_KINDS}
    missing = [k for k, v in picked.items() if v is None]
    if missing:
        return None, notes + [f"coverage kinds unmeasured/ambiguous, cannot project: {missing}"]

    tests = []
    for j in flow.get("job_results", []) or []:
        tid = j.get("test_id") or j.get("job_id")
        verdict = j.get("test_verdict")
        if not tid or verdict not in ("pass", "fail", "skip"):
            continue
        tests.append({"name": str(tid), "status": verdict})
    if not tests:
        return None, notes + ["no terminal-verdict jobs — cannot populate tests[] (min 1)"]

    fml = (report.get("formal") or {})
    tr: dict = {
        "design_name": flow.get("design_name"),
        "functional_coverage": picked["functional"],
        "code_coverage": {"line": picked["line"], "branch": picked["branch"],
                          "toggle": picked["toggle"]},
        "tests": tests,
        "iteration_count": int(flow.get("verif_iteration", 1)),
        "inputs": flow.get("test_report_inputs") or [],
        "sim_engine": "verilator" if primary_backend == "verilator" else "xcelium",
    }

    # Carry the profile's coverage_targets so the synth-side gate reads the SINGLE threshold
    # authority (§5.10) instead of a hardcoded floor. functional has no profile key today, so
    # it is only emitted when the projected value itself already meets the strict 100 — we never
    # invent a laxer functional target the profile did not declare.
    prof_targets = profile.get("coverage_targets") or {}
    ct: dict = {}
    for k in ("line", "branch", "toggle"):
        if isinstance(prof_targets.get(k), (int, float)):
            ct[k] = prof_targets[k]
    if ct:
        tr["coverage_targets"] = ct

    if primary_backend == "verilator":
        tr["coverage_path_note"] = ("IMC absent — line/branch/toggle measured by Verilator "
                                    "verilator_coverage (real, license-free primary path)")

    formal_required = ((profile.get("formal_policy") or {}).get("required") is True
                       or report.get("formal_required") is True)
    if formal_required or flow.get("formal_results"):
        # must_prove_not_proven is taken from the formal fan-in (real), so the synth gate's
        # _verif_formal_required_ok can re-check it without trusting a hand-set flag.
        ff = flow.get("formal_fanin") or {}
        mp_unproven = ff.get("must_prove_unproven")
        tr["formal"] = {
            "tool": "jaspergold",
            "ran": bool(fml.get("ran")),
            "must_prove_not_proven": len(mp_unproven) if isinstance(mp_unproven, list)
            else int(fml.get("must_prove_not_proven", 0) or 0),
        }
        tr["formal_required"] = formal_required
    lessons = report.get("lessons")
    if isinstance(lessons, list):
        tr["lessons"] = lessons
    return tr, notes


def _derive_dimensions(flow: dict, fanin: dict) -> tuple[dict, list[dict]]:
    """Return (dimensions{dim:pass|fail|unknown|not_run}, blockers[]). Each dimension is
    explicit — no default pass."""
    profile = flow.get("profile", {}) or {}
    dyn = fanin["dynamic_fanin"]
    fml = fanin["formal_fanin"]
    ck = fanin["checks"]
    dims: dict[str, str] = {}
    blockers: list[dict] = []

    def dim(name, ok, detail, *, unknown=False, not_run=False):
        if ok:
            dims[name] = "pass"
        else:
            dims[name] = "not_run" if not_run else ("unknown" if unknown else "fail")
            blockers.append({"dimension": name, "detail": detail})

    # evidence_integrity — identity/agreement + all stages passed + expected set present
    ei_ok = all(ck[k]["pass"] for k in (
        "all_stages_present", "all_stages_passed_no_partial",
        "verif_candidate_id_agreement", "rtl_candidate_id_agreement",
        "profile_id_agreement", "plan_id_agreement", "expected_test_set_nonempty"))
    dim("evidence_integrity", ei_ok,
        "; ".join(r for r in fanin["reasons"] if any(
            r.startswith(k) for k in ("all_stages", "verif_candidate", "rtl_candidate",
                                      "profile_id", "plan_id", "expected_test"))) or "integrity fail")

    # dynamic_quality — fan-in clean + all jobs passed
    dq_ok = ck["dynamic_fanin_valid"]["pass"] and ck["dynamic_jobs_all_pass"]["pass"]
    dim("dynamic_quality", dq_ok,
        f"dynamic fan-in: missing={dyn['missing']} stale={dyn['stale']} "
        f"dup={dyn['duplicates']} unexpected={dyn['unexpected']}; "
        f"{ck['dynamic_jobs_all_pass']['detail']}")

    # formal_quality — must-prove closure (pass when profile does not require formal)
    if profile.get("formal_required") is True:
        fq_ok = ck["formal_fanin_valid"]["pass"] and ck["must_prove_complete"]["pass"]
        dim("formal_quality", fq_ok,
            f"must_prove_unproven={fml['must_prove_unproven']} "
            f"missing_partitions={fml['missing']} stale={fml['stale']}")
    else:
        dims["formal_quality"] = "pass"

    # coverage_quality — per-backend ledger clean
    cq_ok = ck["coverage_targets_met_per_backend"]["pass"]
    dim("coverage_quality", cq_ok, ck["coverage_targets_met_per_backend"]["detail"])

    # requirement_closure — 8-state complete
    rc_ok = ck["requirement_closure_complete"]["pass"]
    dim("requirement_closure", rc_ok, ck["requirement_closure_complete"]["detail"])

    # waiver integrity is not a signoff dimension but a hard blocker if violated
    if not ck["waiver_ledger_external_only"]["pass"]:
        blockers.append({"dimension": "evidence_integrity",
                         "detail": ck["waiver_ledger_external_only"]["detail"]})
        dims["evidence_integrity"] = "fail"

    return dims, blockers


def assemble(flow: dict, out_path: str | Path | None = None,
             test_report_out: str | Path | None = None) -> dict:
    """Assemble the canonical release report from the joined flow evidence. When test_report_out
    is given AND the release is accepted with all four gate coverage kinds measured, also write
    the deterministic test_report.json compatibility view (§18.3 — a projection of real ledger
    numbers, never a hand-authored or fabricated report)."""
    fanin = check_fanin(flow)
    dims, blockers = _derive_dimensions(flow, fanin)

    cand = flow.get("candidate", {}) or {}
    profile = flow.get("profile", {}) or {}
    verif_cid = cand.get("verif_candidate_id")
    rtl_cid = cand.get("rtl_candidate_id")
    formal_required = profile.get("formal_required") is True
    fml = fanin["formal_fanin"]

    # knowledge_hygiene: lessons captured or explicitly declined (mirrors gate lesson check).
    lessons = flow.get("lessons")
    lessons_declined = flow.get("lessons_declined")
    kh_ok = (isinstance(lessons, list) and len(lessons) > 0
             and all(isinstance(e, dict) and str(e.get("path", "")).strip() for e in lessons)) or \
            (isinstance(lessons_declined, dict) and str(lessons_declined.get("reason", "")).strip())
    knowledge_hygiene = "pass" if kh_ok else "fail"

    all_dims_pass = all(dims.get(k) == "pass" for k in _DIMENSIONS)
    promotion = "accepted" if (all_dims_pass and not blockers) else "blocked"

    now = datetime.now(timezone.utc).isoformat()
    metrics_dims = {k: dims[k] for k in _DIMENSIONS}
    report = {
        # ── verif_stage_envelope (schema allOf) ──────────────────────────
        "schema_version": "1.0",
        "artifact_type": "verif_release_report",
        "design_name": flow.get("design_name"),
        "flow_id": flow.get("flow_id", "verif-release"),
        "run_tag": flow.get("run_tag"),
        "stage": "release",
        "status": "passed" if promotion == "accepted" else "failed",
        "evidence_grade": flow.get("evidence_grade", "coverage-closed"),
        "candidate": {"verif_candidate_id": verif_cid, "rtl_candidate_id": rtl_cid},
        "engine": {"requested": "deterministic", "actual": "deterministic"},
        "provenance": {
            "profile_id": profile.get("profile_id"),
            "plan_id": (flow.get("plan", {}) or {}).get("plan_id"),
        },
        "attempt": {"stage_attempt": 1, "verif_iteration": int(flow.get("verif_iteration", 1))},
        # ── schema metrics block ─────────────────────────────────────────
        "metrics": {
            "promotion": promotion,
            **metrics_dims,
            "knowledge_hygiene": knowledge_hygiene,
            "blockers": blockers,
            "rtl_candidate_id": rtl_cid,
            "verif_candidate_id": verif_cid,
            "handoff_ref": None,
        },
        # ── TOP-LEVEL gate-consumable mirror (gate_runner verif domain) ───
        "dimensions": metrics_dims,
        "promotion": promotion,
        "blockers": blockers,
        "formal_required": formal_required,
        "formal": {
            "ran": bool(flow.get("formal_results")),
            "must_prove_not_proven": len(fml["must_prove_unproven"]),
        },
        "assembled_at": now,
        "fanin": fanin,
    }
    if isinstance(lessons, list):
        report["lessons"] = lessons
    if isinstance(lessons_declined, dict):
        report["lessons_declined"] = lessons_declined

    if out_path:
        out = Path(out_path)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, indent=2, ensure_ascii=False))

    # Compatibility view (§18.3): deterministic projection, real ledger numbers only.
    if test_report_out:
        tr, tr_notes = project_test_report(flow, report)
        report["test_report_projection"] = {"emitted": tr is not None, "notes": tr_notes}
        if tr is not None:
            trp = Path(test_report_out)
            trp.parent.mkdir(parents=True, exist_ok=True)
            trp.write_text(json.dumps(tr, indent=2, ensure_ascii=False))
    return report


def main() -> int:
    ap = argparse.ArgumentParser(description="Assemble the canonical verification release report.")
    ap.add_argument("--flow-json", required=True, help="joined flow evidence dict")
    ap.add_argument("--out", default=None, help="write verif_release_report.json here")
    ap.add_argument("--test-report-out", default=None,
                    help="write the deterministic test_report.json compatibility view here (§18.3)")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    flow = json.loads(Path(args.flow_json).read_text())
    report = assemble(flow, args.out, args.test_report_out)
    print(json.dumps(report, indent=2 if args.pretty else None))
    return 0 if report["promotion"] == "accepted" else 1


if __name__ == "__main__":
    raise SystemExit(main())
