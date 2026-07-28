#!/home/s8/Babel/.venv/bin/python
"""gate_runner.py — shared quality-gate engine for cadence_harness.

This is the Cadence-port of Babel's `_gate_common/gate_runner.py`. The engine itself
(CLI, config format, exit codes, run_gate logic) is identical; only the per-domain
predicates changed, because the Cadence flow emits a few extra fields the open-source
flow did not (e.g. Voltus `ir_drop_mv`, Conformal `lvs_match`).

CLI:
    $BB_CAD_PYTHON gate_runner.py <gate_type> <artifact_path> [--output <output_path>]

gate_type ∈ {rtl, test, synth, pd, verif, architecture}.

Exit codes:
    0 = pass (all checks green)
    1 = fail (a check failed)
    2 = error (artifact missing / JSON decode error)

⚠️ COUPLING CONTRACT: field names below MUST match the inter-stage JSON schemas
(.claude/schemas/*.schema.json). When you rename a field, update it in three places
atomically: this file, the schema, and render_gate_config.py.
"""
import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path


def _waiver_is_externally_authorized(w) -> bool:
    """A coverage waiver may bypass a coverage predicate ONLY when it references an
    EXTERNAL, auditable ledger entry — never on a self-asserted `authorized: true`.

    Verification refactor plan §5.6/§11.6/§18.1: the producer of an artifact must not be
    able to grant itself a pass. A bypass therefore requires the structured, non-self-
    grantable fields that only an external `verification_waiver_ledger.json` entry carries:
      - waiver_id      (external ledger id, e.g. VRF-WVR-0007)
      - approver       (named human or policy id — NOT the report author)
      - expires_at     (waivers are time-boxed)
      - scope          (object naming the candidate_id / metric_ids it covers)

    This predicate is intentionally pure-dict (no filesystem): it enforces the SHAPE that
    only a ledger-backed waiver can satisfy. Actual ledger resolution + expiry + scope
    matching is done fail-closed by waiver_validator.py at release time. A bare
    `{"authorized": true}` (the historic chiplet_example / NEG-001 blanket self-waiver)
    now FAILS this shape and therefore does NOT bypass the coverage gate."""
    if not isinstance(w, dict):
        return False
    if w.get("authorized") is not True:
        return False
    if not str(w.get("waiver_id", "")).strip():
        return False
    if not str(w.get("approver", "")).strip():
        return False
    if not str(w.get("expires_at", "")).strip():
        return False
    if not isinstance(w.get("scope"), dict):
        return False
    return True


def _cov_or_waiver(cov_fn):
    """Wrap a test-domain coverage predicate. A coverage predicate passes when the actual
    coverage meets target, OR when an EXTERNALLY-authorized waiver (see
    `_waiver_is_externally_authorized`) covers it. A self-asserted bare
    `coverage_waiver.authorized=true` no longer bypasses anything — it fails the shape and
    is recorded as verification debt via the `coverage_waiver_debt` warning.
    (Verification refactor plan §5.6 / §18.1 P0 containment; supersedes 2026-07-08 §3.4.)"""
    def fn(d):
        if _waiver_is_externally_authorized(d.get("coverage_waiver")):
            return True
        return cov_fn(d)
    return fn


def _lesson_captured(d) -> bool:
    """Local-learning-loop enforcement (shape-only, no filesystem).

    Pass when the producer stage captured at least one reusable lesson, OR explicitly
    declined with a reason. A silent skip fails. This is the gate-side twin of the
    PreToolUse hook bb-hook-handoff-lesson-check (which covers all 5 stages incl.
    architect; the gate covers rtl/test/synth/pd only).

    Accepts (any one):
      - `lessons`: non-empty list, every entry a dict with a non-empty `path` pointing
        at a wiki/lessons/<stage>/*.md written by /bb-capture-lesson.
      - `lessons_declined`: object with a non-empty `reason` string (the justified
        opt-out — modeled on coverage_waiver, so a trivial stage is not forced to emit
        noise but must make the decision explicit and auditable).

    Deliberately does NOT os.path.exists the path: file-reality is guaranteed upstream
    by capture_lesson.py (fail-closed frontmatter validation) and by the handoff hook.
    Keeping the predicate pure-dict preserves the predicate(d)->bool contract and keeps
    the gate deterministic across invocation cwds.
    """
    lessons = d.get("lessons")
    if isinstance(lessons, list) and len(lessons) > 0:
        if all(isinstance(e, dict) and str(e.get("path", "")).strip() for e in lessons):
            return True
    declined = d.get("lessons_declined")
    if isinstance(declined, dict) and str(declined.get("reason", "")).strip():
        return True
    return False


def _rtl_tool_verdict_ok(d) -> bool:
    """HV-MIRROR-01: the RTL gate must reject a false PASS produced by a tool that exited
    rc != expect_rc while the report hand-set status to 'pass'.

    The deterministic assembler (assemble_rtl_report.tool_verdict_ok) computes this and stamps
    static_status.tool_verdict_ok on rtl_artifact.json. The gate re-asserts it: when the field
    is present it MUST be True; when absent (legacy monolithic artifact that predates the
    split-flow path) it default-passes so old artifacts stay byte-compatible. This is the twin
    of how the synth Stage-0 helpers default-pass on absent fields and turn strict when the
    split-flow assembler sets them. A producer cannot self-grant a pass: the underlying verdict
    is derived from per-tool exit_code vs expect_rc + external-waiver shape, never from a bare
    boolean the report author typed."""
    ss = d.get("static_status")
    if not isinstance(ss, dict) or "tool_verdict_ok" not in ss:
        return True  # legacy artifact — field absent, default-pass
    return ss.get("tool_verdict_ok") is True


# ── Synthesis Stage-0 gate helpers ───────────────────────────────────────
# Each helper default-PASSES when its field is absent (legacy monolithic synth_report
# carries none of the Stage-0 fields), and turns STRICT only when the split-flow
# assembler sets the field — mirroring how the PD gate's em_evidence_status defaults to
# "parsed" for legacy artifacts. This keeps legacy byte-compatible while the Stage-0
# path cannot lie (synthesis refactor plan §14.10/§4.17).

def _synth_power_not_fabricated_zero(p) -> bool:
    """power.total_mw may be null (unknown) but MUST NOT be a fabricated 0 when the
    method/budget says unknown. Absent `power` (legacy) → pass."""
    if not isinstance(p, dict):
        return True
    total = p.get("total_mw")
    verdict = p.get("budget_verdict")
    if total == 0 and verdict in ("not_evaluable", "advisory", None):
        return False
    return True


def _synth_dft_claim_ok(dft) -> bool:
    """architecture-readiness DFT MUST prohibit a manufacturing_test_claim. Absent `dft`
    (legacy) → pass. production-test enforcement lives in synth_fanin/profile (MODUS check)."""
    if not isinstance(dft, dict):
        return True
    if dft.get("profile") == "architecture-readiness":
        return dft.get("manufacturing_test_claim") == "prohibited"
    return True


def _synth_candidate_ok(c) -> bool:
    """When a candidate identity is present it must carry release_candidate_id + netlist sha.
    Absent (legacy) → pass."""
    if not isinstance(c, dict):
        return True
    return bool(c.get("release_candidate_id") and c.get("netlist_sha256"))


def _synth_unconstrained_ok(u) -> bool:
    """Zero UNEXPLAINED unconstrained paths. Absent (legacy) → pass."""
    if not isinstance(u, dict):
        return True
    return int(u.get("unexplained", 0)) == 0


# ── Verification release-gate helpers ─────────────────────────────────────
# The `verif` domain gates the CANONICAL verification_release_report.json (the signoff
# artifact assembled by assemble_release.py). Unlike the legacy `test` gate — which reads
# a hand-assembled test_report.json — the verif gate demands machine-checkable evidence
# integrity: the report must name its candidate, resolve its dimension verdicts, and carry
# zero promotion blockers. Every helper default-PASSES when its field is absent so a legacy
# report routed here still behaves, and turns STRICT only when the split-flow assembler
# populates the field (mirrors the synth Stage-0 convention). Refactor plan §18.1.

_VERIF_DIMENSIONS = (
    "evidence_integrity", "dynamic_quality", "formal_quality",
    "coverage_quality", "requirement_closure",
)


def _verif_dimensions_ok(d) -> bool:
    """Every required signoff dimension must be explicitly `pass`. `unknown`/`not_run`/
    `fail`/absent all block — a dimension that was never evaluated is NOT a pass.
    Absent `dimensions` object (legacy) → pass (the legacy `test` gate covered it)."""
    dims = d.get("dimensions")
    if not isinstance(dims, dict):
        return True
    return all(dims.get(k) == "pass" for k in _VERIF_DIMENSIONS)


def _verif_promotion_ok(d) -> bool:
    """The release worker's promotion decision must be `accepted` with zero blockers.
    Absent `promotion` (legacy) → pass."""
    prom = d.get("promotion")
    if prom is None:
        return True
    if prom != "accepted":
        return False
    return len(d.get("blockers", []) or []) == 0


def _verif_candidate_ok(c) -> bool:
    """When a candidate identity is present it must carry verif_candidate_id +
    rtl_candidate_id (a single RTL sha is insufficient — refactor plan §8.3).
    Absent (legacy) → pass."""
    if not isinstance(c, dict):
        return True
    return bool(c.get("verif_candidate_id") and c.get("rtl_candidate_id"))


def _verif_formal_required_ok(d) -> bool:
    """When the profile marks formal required, the report must carry a formal section with
    ran==true and must_prove_not_proven==0. Absent `formal_required` flag (legacy) → pass."""
    if d.get("formal_required") is not True:
        return True
    f = d.get("formal")
    if not isinstance(f, dict):
        return False
    if f.get("ran") is not True:
        return False
    return int(f.get("must_prove_not_proven", 1)) == 0


# Legacy strict coverage floor — used only when the report carries no profile coverage_targets
# (preserves chiplet_example byte-compat; new flows project coverage_targets from the profile,
# which is the single threshold authority per the verification refactor §5.10).
_LEGACY_COVERAGE_TARGETS = {"functional": 100, "line": 100, "branch": 95, "toggle": 90}


def _cov_targets(d) -> dict:
    """Resolve the coverage thresholds for this report. The profile is the single authority:
    if the (projected) report carries a coverage_targets block, use it verbatim; otherwise fall
    back to the legacy strict floor. A partial block inherits the legacy value per-kind so a
    profile that only pins line/branch/toggle still gates functional."""
    ct = d.get("coverage_targets")
    if not isinstance(ct, dict):
        return dict(_LEGACY_COVERAGE_TARGETS)
    resolved = dict(_LEGACY_COVERAGE_TARGETS)
    for k in resolved:
        v = ct.get(k)
        if isinstance(v, (int, float)):
            resolved[k] = v
    return resolved


def _cov_meets(d, kind: str, value) -> bool:
    """value >= the profile-resolved target for `kind`. None value never passes."""
    if not isinstance(value, (int, float)):
        return False
    return value >= _cov_targets(d)[kind]


# ── Per-domain gate configuration ────────────────────────────────────────
# `required_fields`  — presence check on the artifact top level.
# `checks`           — name -> predicate(d) -> bool.  (predicate wrapped in try/except.)
# `warnings`         — name -> (predicate(d), detail). False emits a warning but does not fail.
GATE_CONFIGS = {
    "rtl": {
        "name": "RTL Quality Gate",
        "required_fields": ["design_name", "top_module", "modules", "file_list", "lint_clean"],
        "checks": {
            "lint_clean": lambda d: bool(d.get("lint_clean")) is True,
            "modules_nonempty": lambda d: len(d.get("modules", [])) > 0,
            "file_list_valid": lambda d: bool(d.get("file_list", "").strip()),
            # HV-MIRROR-01: typed tool-exit verdict must hold. When the assembler set
            # static_status.tool_verdict_ok (split-flow path), it MUST be True — a successful
            # runner whose tool exited rc != expect_rc, with no externally-authorized waiver,
            # cannot pass. Absent (legacy monolithic artifact) → default-pass, so old reports
            # stay byte-compatible while the new path cannot lie (RTLDEF-VER-009 containment).
            "tool_verdict_ok": _rtl_tool_verdict_ok,
            "lesson_captured": _lesson_captured,
        },
    },
    "test": {
        "name": "Test Quality Gate",
        "required_fields": ["design_name", "functional_coverage", "code_coverage", "tests"],
        "checks": {
            # Coverage checks are waiver-aware (see _cov_or_waiver): only an EXTERNALLY-
            # authorized, ledger-backed waiver (waiver_id+approver+expires_at+scope) can
            # bypass them. A bare self-asserted coverage_waiver.authorized=true no longer
            # bypasses anything (NEG-001 containment). Thresholds come from the report's
            # profile coverage_targets (single authority §5.10), legacy floor when absent.
            "functional_coverage_target": _cov_or_waiver(
                lambda d: _cov_meets(d, "functional", d.get("functional_coverage"))),
            # `(d.get("code_coverage") or {})` is None-safe: the IMC-absent path emits
            # code_coverage=null (fail-closed, never handed off), but a malformed/partial
            # report could still reach the gate — guard so it fails cleanly instead of
            # raising AttributeError inside the predicate.
            "line_coverage_target": _cov_or_waiver(
                lambda d: _cov_meets(d, "line", (d.get("code_coverage") or {}).get("line"))),
            "branch_coverage_target": _cov_or_waiver(
                lambda d: _cov_meets(d, "branch", (d.get("code_coverage") or {}).get("branch"))),
            "toggle_coverage_target": _cov_or_waiver(
                lambda d: _cov_meets(d, "toggle", (d.get("code_coverage") or {}).get("toggle"))),
            "all_tests_pass": lambda d: (
                len(d.get("tests", [])) > 0
                and all(t.get("status") == "pass" for t in d.get("tests", []))
            ),
            "lesson_captured": _lesson_captured,
        },
        "warnings": {
            # Fires (emits the debt detail) when an EXTERNALLY-authorized waiver is active —
            # non-blocking, but the debt is now visible in the gate result. A bare self-
            # asserted authorized:true no longer bypasses (it fails the coverage checks
            # directly), so this warning only fires on a real, ledger-backed waiver.
            "coverage_waiver_debt": (
                lambda d: not _waiver_is_externally_authorized(d.get("coverage_waiver")),
                "Coverage gate bypassed by an externally-authorized coverage_waiver — verification debt recorded; re-close before signoff.",
            ),
        },
    },
    "verif": {
        "name": "Verification Release Gate",
        # Gates the CANONICAL verification_release_report.json (assembled by
        # assemble_release.py), NOT a hand-written test_report. Every field default-passes
        # when absent so a legacy report routed here still behaves; the split-flow assembler
        # populates them and turns the gate STRICT. Refactor plan §18.1.
        "required_fields": ["design_name"],
        "checks": {
            # Every required signoff dimension must be an explicit `pass` — unknown/not_run/
            # fail/absent all block (a never-evaluated dimension is not a pass).
            "signoff_dimensions_pass": lambda d: _verif_dimensions_ok(d),
            # promotion == accepted with zero blockers.
            "promotion_accepted": lambda d: _verif_promotion_ok(d),
            # candidate identity: verif_candidate_id + rtl_candidate_id both present.
            "candidate_identity_present": lambda d: _verif_candidate_ok(d.get("candidate")),
            # when the profile marks formal required, must-prove set must be fully proven.
            "formal_required_satisfied": lambda d: _verif_formal_required_ok(d),
            "lesson_captured": _lesson_captured,
        },
    },
    "synth": {
        "name": "Synthesis Quality Gate",
        "required_fields": ["design_name", "wns_ns", "area_um2", "cell_count", "corners",
                            "cdc_clean", "lec_match"],
        "checks": {
            # Legacy checks (unchanged — byte-compatible with the prior gate).
            "timing_met": lambda d: d.get("wns_ns", -1) >= 0
                                    and bool(d.get("corners"))
                                    and all(c.get("timing_met") is True for c in d["corners"]),
            "area_reasonable": lambda d: d.get("area_um2", 0) > 0,
            "cells_exist": lambda d: d.get("cell_count", 0) > 0,
            "cdc_clean": lambda d: d.get("cdc_clean") is True,
            # Stage-0 (§4.14): RDC is now a SEPARATE verdict. Legacy reports carry no
            # rdc_clean (None) → pass; the split flow must set it True.
            "rdc_clean_present_or_legacy": lambda d: d.get("rdc_clean") in (True, None),
            "lec_match": lambda d: d.get("lec_match") is True,
            # Stage-0 new checks (default-pass when absent = legacy; strict when present).
            # §4.4: a FINAL synth_report MUST NOT be partial.
            "partial_not_promoted": lambda d: d.get("partial") is not True,
            # §4.3: hold proven independently per view; a missing/incomplete hold fails.
            "hold_separated": lambda d: d.get("hold_separated") is not False,
            # §4.22: native timing units captured + normalized (ASAP7 1ps → ns); unknown fails.
            "timing_unit_normalized": lambda d: d.get("timing_unit_normalized") is not False,
            # §4.5: unknown power stays null, never a fabricated 0.
            "power_unknown_not_zero": lambda d: _synth_power_not_fabricated_zero(d.get("power")),
            # §4.15/§16.1: architecture-readiness DFT must prohibit a manufacturing claim.
            "dft_claim_boundary": lambda d: _synth_dft_claim_ok(d.get("dft")),
            # §4.1: when a candidate identity is present it must be complete.
            "candidate_identity_present": lambda d: _synth_candidate_ok(d.get("candidate")),
            # §4.13/§9.6: zero unexplained unconstrained paths.
            "unconstrained_accounted": lambda d: _synth_unconstrained_ok(d.get("unconstrained_paths")),
            "lesson_captured": _lesson_captured,
        },
    },
    "pd": {
        "name": "PD Quality Gate",
        "required_fields": ["design_name", "drc_violations", "lec_match", "timing_corners",
                            "gds_path", "physverify_ok", "ir_drop_mv", "em_violations", "power_mw",
                            "evidence_grade"],
        "checks": {
            "drc_clean": lambda d: d.get("drc_violations", 1) == 0,
            # Stage-0: lec_match is canonical (was lvs_match). lvs_match remains a compat alias
            # the aggregator forces equal; a present-but-differing lvs_match is a warning below.
            "logical_equivalence_clean": lambda d: bool(d.get("lec_match")) is True,
            "timing_met": lambda d: bool(d.get("timing_corners"))
                                    and all(c.get("timing_met") is True for c in d["timing_corners"]),
            "gds_exists": lambda d: bool(d.get("gds_path")),
            "physverify_clean": lambda d: bool(d.get("physverify_ok")) is True,
            "ir_evidence_present": lambda d: isinstance(d.get("ir_drop_mv"), (int, float)),
            "power_evidence_present": lambda d: (
                isinstance(d.get("power_mw"), (int, float))
                or isinstance(d.get("power_mw"), dict)
                and isinstance(d.get("power_mw", {}).get("total"), (int, float))
            ),
            # Stage-0 (§4.8): a missing-EM-as-0 path is banned. em_evidence_status defaults to
            # "parsed" for legacy artifacts (backward compat), but an explicit "unparsed" /
            # "not_evaluated" fails the gate even when em_violations==0.
            "em_clean": lambda d: d.get("em_violations") == 0
                                  and d.get("em_evidence_status", "parsed") == "parsed",
            "lesson_captured": _lesson_captured,
        },
        "warnings": {
            # ASAP7 @0.7V is IR-sensitive. The 35mV target is a research-flow soft budget;
            # Voltus evidence is still mandatory via required_fields above.
            "ir_drop_soft_budget": (
                lambda d: isinstance(d.get("ir_drop_mv"), (int, float)) and d["ir_drop_mv"] < 35.0,
                "Voltus IR drop is outside the soft 35mV budget; keep PDN improvement open.",
            ),
            # Stage-0: lvs_match is a compat alias. If a producer sets both and they differ,
            # surface it (predicate True = no drift / fine; False emits the detail — same
            # convention as ir_drop_soft_budget above). The aggregator forces them equal, so
            # a drift means a hand-edit.
            "lvs_lec_match_drift": (
                lambda d: not (d.get("lvs_match") is not None
                               and d.get("lec_match") is not None
                               and bool(d.get("lvs_match")) != bool(d.get("lec_match"))),
                "lvs_match != lec_match — compat alias drift; the aggregator should force them equal.",
            ),
        },
    },
    # Architecture gate (plan §9.1). Runs on architecture_static_report.json — the aggregated
    # AC-Gn static evidence. The total-PASS predicate (§9.2) is enforced by architecture_static_gate
    # into gate_summary.gate_pass; this gate re-asserts the machine-judgeable conditions so a
    # hand-edited report cannot slip a false green past bb-gate. `high<=2` leniency is RETIRED.
    "architecture": {
        "name": "Architecture Quality Gate",
        "required_fields": ["design_name", "status", "evidence_grade", "check_evidence",
                            "gate_summary"],
        "checks": {
            "status_pass": lambda d: d.get("status") == "pass",
            "gate_pass_true": lambda d: bool(d.get("gate_summary", {}).get("gate_pass")) is True,
            "zero_critical": lambda d: d.get("gate_summary", {}).get("critical", 1) == 0,
            "zero_high": lambda d: d.get("gate_summary", {}).get("high", 1) == 0,
            "reverse_coverage_all_pass":
                lambda d: bool(d.get("gate_summary", {}).get("reverse_coverage_all_pass")) is True,
            "no_unknown_partial_toolerror":
                lambda d: d.get("gate_summary", {}).get("has_unknown_partial_toolerror", True) is False,
            "candidate_identity_consistent":
                lambda d: bool(d.get("gate_summary", {}).get("candidate_identity_consistent")) is True,
            # every check_evidence entry must carry its reverse-coverage denominator (§4.4)
            "every_check_has_denominator": lambda d: bool(d.get("check_evidence")) and all(
                ("population_definition" in c and "reverse_coverage" in c)
                for c in d.get("check_evidence", [])),
        },
        "warnings": {
            # mutation-demonstrated is the target grade; a lower grade is a soft signal the mutation
            # suite did not run (or a family was not caught) — surfaced, not a hard block here since
            # the static gate already hard-blocks on gate_pass.
            "mutation_demonstrated_grade": (
                lambda d: d.get("evidence_grade") in ("mutation-demonstrated", "independently-reviewed"),
                "evidence_grade below mutation-demonstrated — run the mutation suite for teeth.",
            ),
        },
    },
}


def run_gate(gate_type: str, artifact: dict) -> dict:
    """Run one gate against a loaded artifact dict. Returns the result envelope."""
    cfg = GATE_CONFIGS[gate_type]
    checks: dict[str, dict] = {}
    warnings: dict[str, dict] = {}
    all_pass = True

    # 1. required-field presence
    for field in cfg["required_fields"]:
        if field not in artifact:
            checks[f"field_{field}"] = {"pass": False, "detail": f"Missing required field: {field}"}
            all_pass = False

    # 2. predicate checks (each wrapped; exception -> fail with detail)
    for name, fn in cfg["checks"].items():
        try:
            passed = bool(fn(artifact))
        except Exception as e:  # noqa: BLE001
            checks[name] = {"pass": False, "detail": f"check raised: {e}"}
            all_pass = False
            continue
        checks[name] = {"pass": passed}
        if not passed:
            all_pass = False

    # 3. warning predicates (non-blocking, but serialized for downstream evidence).
    for name, spec in cfg.get("warnings", {}).items():
        fn, detail = spec
        try:
            passed = bool(fn(artifact))
        except Exception as e:  # noqa: BLE001
            warnings[name] = {"pass": False, "detail": f"warning check raised: {e}"}
            continue
        warnings[name] = {"pass": passed}
        if not passed:
            warnings[name]["detail"] = detail

    passed_n = sum(1 for c in checks.values() if c.get("pass"))
    return {
        "pass": all_pass,
        "gate_type": gate_type,
        "gate_name": cfg["name"],
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "checks": checks,
        "warnings": warnings,
        "summary": f"{passed_n}/{len(checks)} checks passed",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="cadence_harness quality gate runner")
    ap.add_argument("gate_type", choices=list(GATE_CONFIGS.keys()))
    ap.add_argument("artifact_path", help="path to the upstream artifact JSON")
    ap.add_argument("--output", "-o", help="write result JSON here (else stdout only)")
    args = ap.parse_args()

    p = Path(args.artifact_path)
    if not p.is_file():
        print(json.dumps({"pass": False, "error": f"artifact not found: {p}"}))
        return 2
    try:
        artifact = json.loads(p.read_text())
    except json.JSONDecodeError as e:
        print(json.dumps({"pass": False, "error": f"JSON decode error: {e}"}))
        return 2

    # Hard size cap (mirrors the 10 MB cap in validate-input-schema hook)
    if p.stat().st_size > 10 * 1024 * 1024:
        print(json.dumps({"pass": False, "error": "artifact exceeds 10 MB cap"}))
        return 2

    result = run_gate(args.gate_type, artifact)

    if args.output:
        out = Path(args.output)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
