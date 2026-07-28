#!/home/s8/Babel/.venv/bin/python
"""Lightweight regression tests for cadence_harness gate predicates.

Covers all four gate domains:
  - rtl   : lint_clean, modules nonempty, file_list valid, required fields
  - test  : functional/line/branch/toggle thresholds, all_tests_pass, required fields
  - synth : timing/area/cells/cdc/lec (legacy)
  - pd    : drc/lvs/timing/gds/physverify/ir/power/em (legacy)

Both pytest-discoverable (``test_*`` functions) and runnable as a plain script
(``$BB_CAD_PYTHON test_gate_runner.py`` — see ``.claude/cadence-harness.json``
gateTests), which the script-style ``main()`` shim preserves.
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gate_runner import run_gate  # noqa: E402


def assert_true(value: bool, message: str) -> None:
    if not value:
        raise AssertionError(message)


# ── Fixture builders ──────────────────────────────────────────────────────

def make_rtl_base() -> dict:
    """Minimal rtl_artifact that satisfies rtl_artifact.schema.json required
    fields + gate_runner rtl predicates."""
    return {
        "design_name": "demo",
        "top_module": "demo_top",
        "modules": [
            {"name": "demo_top", "file": "rtl/demo/demo_top.sv"},
            {"name": "demo_sub", "file": "rtl/demo/demo_sub.sv"},
        ],
        "file_list": "designs/demo/rtl/file_list.f",
        "lint_clean": True,
        "lessons_declined": {"reason": "gate regression fixture"},
    }


def make_test_base() -> dict:
    """Minimal test_report that satisfies test_report.schema.json required
    fields + gate_runner test predicates at the threshold boundary
    (functional==100, line==100, branch==95, toggle==90)."""
    return {
        "design_name": "demo",
        "functional_coverage": 100,
        "code_coverage": {
            "line": 100,
            "branch": 95,
            "toggle": 90,
        },
        "tests": [
            {"name": "smoke", "status": "pass"},
            {"name": "corner", "status": "pass"},
        ],
        "lessons_declined": {"reason": "gate regression fixture"},
    }


def make_synth_base() -> dict:
    return {
        "design_name": "demo",
        "wns_ns": 0.01,
        "area_um2": 10.0,
        "cell_count": 12,
        "corners": [{"corner": "tt", "wns_ns": 0.01, "timing_met": True}],
        "cdc_clean": True,
        "lec_match": True,
    }


def make_pd_base() -> dict:
    return {
        "design_name": "demo",
        "drc_violations": 0,
        "lvs_match": True,
        "lec_match": True,
        "timing_corners": [{"corner": "tt", "wns_ns": 0.01, "timing_met": True}],
        "gds_path": "designs/demo/gdsii/demo.gds",
        "physverify_ok": True,
        "ir_drop_mv": 20.0,
        "em_violations": 0,
        "em_evidence_status": "parsed",
        "power_mw": {"total": 1.0},
        "evidence_grade": "research_closure",
        "lessons_declined": {"reason": "gate regression fixture"},
    }


def make_verif_base() -> dict:
    """Minimal verification_release_report that satisfies the `verif` gate: every signoff
    dimension explicitly pass, promotion accepted with zero blockers, candidate identity
    complete, formal not required."""
    return {
        "design_name": "demo",
        "dimensions": {
            "evidence_integrity": "pass",
            "dynamic_quality": "pass",
            "formal_quality": "pass",
            "coverage_quality": "pass",
            "requirement_closure": "pass",
        },
        "promotion": "accepted",
        "blockers": [],
        "candidate": {"verif_candidate_id": "VER-C0001", "rtl_candidate_id": "RTL-C0001"},
        "lessons_declined": {"reason": "gate regression fixture"},
    }


def make_external_waiver() -> dict:
    """A ledger-backed waiver that legitimately bypasses a coverage predicate — external
    id + named approver + expiry + scope. Contrast with the bare self-waiver in NEG-001."""
    return {
        "authorized": True,
        "waiver_id": "VRF-WVR-0007",
        "approver": "user (explicit directive)",
        "expires_at": "2026-12-31T00:00:00Z",
        "scope": {"candidate_id": "VER-C0001", "metric_ids": ["toggle:top/u_debug"]},
        "reason": "debug-only signals, compensating directed test tracked",
    }


# ── RTL domain ────────────────────────────────────────────────────────────

def test_rtl_passes_on_valid_artifact() -> None:
    r = run_gate("rtl", make_rtl_base())
    assert_true(r["pass"], "valid rtl_artifact must pass the rtl gate")
    assert_true(r["checks"]["lint_clean"]["pass"], "lint_clean=true must pass its check")
    assert_true(r["checks"]["modules_nonempty"]["pass"], "non-empty modules must pass its check")
    assert_true(r["checks"]["file_list_valid"]["pass"], "non-empty file_list must pass its check")


def test_rtl_fails_when_lint_not_clean() -> None:
    art = make_rtl_base()
    art["lint_clean"] = False
    r = run_gate("rtl", art)
    assert_true(not r["pass"], "rtl gate must fail when lint_clean is False")
    assert_true(not r["checks"]["lint_clean"]["pass"], "lint_clean=false must be explicit")


def test_rtl_fails_when_modules_empty() -> None:
    art = make_rtl_base()
    art["modules"] = []
    r = run_gate("rtl", art)
    assert_true(not r["pass"], "rtl gate must fail when modules is empty")
    assert_true(not r["checks"]["modules_nonempty"]["pass"], "empty modules must be explicit")


def test_rtl_fails_when_file_list_blank() -> None:
    art = make_rtl_base()
    art["file_list"] = "   "
    r = run_gate("rtl", art)
    assert_true(not r["pass"], "rtl gate must fail when file_list is blank")
    assert_true(not r["checks"]["file_list_valid"]["pass"], "blank file_list must be explicit")


def test_rtl_fails_on_missing_required_field() -> None:
    art = make_rtl_base()
    art.pop("top_module")
    r = run_gate("rtl", art)
    assert_true(not r["pass"], "rtl gate must fail when a required field is missing")
    assert_true(not r["checks"]["field_top_module"]["pass"], "missing top_module must be explicit")


# ── TEST domain ───────────────────────────────────────────────────────────

def test_test_passes_at_threshold_boundary() -> None:
    """Boundary values: functional==100, line==100, branch==95, toggle==90."""
    r = run_gate("test", make_test_base())
    assert_true(r["pass"], "test_report at threshold boundary must pass the test gate")
    assert_true(r["checks"]["functional_coverage_target"]["pass"], "functional==100 must pass")
    assert_true(r["checks"]["line_coverage_target"]["pass"], "line==100 must pass")
    assert_true(r["checks"]["branch_coverage_target"]["pass"], "branch==95 must pass")
    assert_true(r["checks"]["toggle_coverage_target"]["pass"], "toggle==90 must pass")
    assert_true(r["checks"]["all_tests_pass"]["pass"], "all-pass tests must pass")


def test_test_fails_when_functional_below_100() -> None:
    art = make_test_base()
    art["functional_coverage"] = 99
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when functional_coverage < 100")
    assert_true(not r["checks"]["functional_coverage_target"]["pass"], "functional=99 must be explicit")


def test_test_fails_when_line_below_100() -> None:
    art = make_test_base()
    art["code_coverage"]["line"] = 99
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when code_coverage.line < 100")
    assert_true(not r["checks"]["line_coverage_target"]["pass"], "line=99 must be explicit")


def test_test_fails_when_branch_below_95() -> None:
    art = make_test_base()
    art["code_coverage"]["branch"] = 94
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when code_coverage.branch < 95")
    assert_true(not r["checks"]["branch_coverage_target"]["pass"], "branch=94 must be explicit")


def test_test_fails_when_toggle_below_90() -> None:
    art = make_test_base()
    art["code_coverage"]["toggle"] = 89
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when code_coverage.toggle < 90")
    assert_true(not r["checks"]["toggle_coverage_target"]["pass"], "toggle=89 must be explicit")


def test_test_fails_when_a_test_does_not_pass() -> None:
    art = make_test_base()
    art["tests"].append({"name": "failing", "status": "fail"})
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when any test status != pass")
    assert_true(not r["checks"]["all_tests_pass"]["pass"], "non-pass test must be explicit")


def test_test_fails_on_missing_code_coverage() -> None:
    art = make_test_base()
    art.pop("code_coverage")
    r = run_gate("test", art)
    assert_true(not r["pass"], "test gate must fail when code_coverage is missing")
    assert_true(not r["checks"]["field_code_coverage"]["pass"], "missing code_coverage must be explicit")


# ── SYNTH domain (legacy) ─────────────────────────────────────────────────

def test_synth_fails_without_cdc_lec_evidence() -> None:
    synth_missing = make_synth_base()
    synth_missing.pop("cdc_clean")
    synth_missing.pop("lec_match")
    r = run_gate("synth", synth_missing)
    assert_true(not r["pass"], "synth gate must fail without CDC/LEC evidence")
    assert_true(not r["checks"]["field_cdc_clean"]["pass"], "missing cdc_clean must be explicit")
    assert_true(not r["checks"]["field_lec_match"]["pass"], "missing lec_match must be explicit")


def test_synth_fails_on_lec_mismatch() -> None:
    synth_bad_lec = make_synth_base()
    synth_bad_lec["lec_match"] = False
    r = run_gate("synth", synth_bad_lec)
    assert_true(not r["pass"], "synth gate must fail on LEC mismatch")
    assert_true(not r["checks"]["lec_match"]["pass"], "LEC mismatch must be explicit")


# ── PD domain (legacy) ────────────────────────────────────────────────────

def test_pd_fails_without_rail_analysis_ir_evidence() -> None:
    pd_missing_rail = make_pd_base()
    pd_missing_rail.pop("ir_drop_mv")
    r = run_gate("pd", pd_missing_rail)
    assert_true(not r["pass"], "PD gate must fail without rail-analysis IR evidence")
    assert_true(not r["checks"]["field_ir_drop_mv"]["pass"], "missing ir_drop_mv must be explicit")


def test_pd_fails_when_power_total_unparsed() -> None:
    pd_null_power = make_pd_base()
    pd_null_power["power_mw"] = {"total": None}
    r = run_gate("pd", pd_null_power)
    assert_true(not r["pass"], "PD gate must fail when power total is unparsed/null")
    assert_true(not r["checks"]["power_evidence_present"]["pass"], "null power total must be explicit")


def test_pd_ir_soft_budget_miss_does_not_fail() -> None:
    pd_high_ir = make_pd_base()
    pd_high_ir["ir_drop_mv"] = 45.0
    r = run_gate("pd", pd_high_ir)
    assert_true(r["pass"], "IR soft-budget miss should not hard-fail the research-flow PD gate")
    assert_true(not r["warnings"]["ir_drop_soft_budget"]["pass"], "IR soft-budget miss must warn")


# ── Verification refactor Stage-0 negative fixtures (NEG-001..018 subset) ──
# Each fixture encodes a false-green the pre-refactor harness accepted; the gate MUST now
# block it. Refactor plan §22.2. The runner/parser NEGs (002-006, 011-012) are covered by
# the per-skill parser tests; the gate-level NEGs live here.

def test_neg001_self_waiver_plus_empty_tests_blocks() -> None:
    """NEG-001: coverage all 0, tests empty, bare self-asserted coverage_waiver.authorized.
    Must fail — the self-waiver no longer bypasses AND empty tests is not a vacuous pass."""
    art = {
        "design_name": "demo",
        "functional_coverage": 0,
        "code_coverage": {"line": 0, "branch": 0, "toggle": 0},
        "tests": [],
        "coverage_waiver": {"authorized": True, "reason": "self asserted"},
        "lessons_declined": {"reason": "neg fixture"},
    }
    r = run_gate("test", art)
    assert_true(not r["pass"], "NEG-001 self-waiver + empty tests must be blocked")
    assert_true(not r["checks"]["all_tests_pass"]["pass"], "empty tests must not vacuously pass")
    assert_true(not r["checks"]["functional_coverage_target"]["pass"],
                "bare self-waiver must not bypass functional coverage")


def test_neg001b_empty_tests_alone_blocks() -> None:
    """The all([]) vacuous-true fix in isolation: full coverage but zero tests must fail."""
    art = make_test_base()
    art["tests"] = []
    r = run_gate("test", art)
    assert_true(not r["pass"], "zero tests must fail even at full coverage")
    assert_true(not r["checks"]["all_tests_pass"]["pass"], "empty tests must be explicit")


def test_external_ledger_waiver_bypasses_coverage() -> None:
    """Positive contrast: a real ledger-backed waiver (id+approver+expiry+scope) with tests
    present DOES bypass the coverage predicate it scopes, and records debt."""
    art = make_test_base()
    art["code_coverage"]["toggle"] = 70  # below the 90 legacy target
    art["coverage_waiver"] = make_external_waiver()
    r = run_gate("test", art)
    assert_true(r["pass"], "externally-authorized waiver must bypass the coverage gate")
    assert_true(not r["warnings"]["coverage_waiver_debt"]["pass"],
                "active external waiver must record debt warning")


def test_neg013_expired_or_unscoped_waiver_shape_does_not_bypass() -> None:
    """NEG-013 shape half: a waiver missing approver/expiry/scope is not ledger-backed and
    must NOT bypass (full expiry/scope resolution is waiver_validator.py's job at release)."""
    art = make_test_base()
    art["code_coverage"]["toggle"] = 50
    art["coverage_waiver"] = {"authorized": True, "reason": "no ledger backing"}
    r = run_gate("test", art)
    assert_true(not r["pass"], "non-ledger waiver shape must not bypass coverage")
    assert_true(not r["checks"]["toggle_coverage_target"]["pass"], "toggle=50 must be explicit")


# ── VERIF domain (canonical release gate) ─────────────────────────────────

def test_verif_passes_on_clean_release_report() -> None:
    r = run_gate("verif", make_verif_base())
    assert_true(r["pass"], "clean verification_release_report must pass the verif gate")
    assert_true(r["checks"]["signoff_dimensions_pass"]["pass"], "all-pass dimensions must pass")
    assert_true(r["checks"]["promotion_accepted"]["pass"], "accepted+zero-blockers must pass")
    assert_true(r["checks"]["candidate_identity_present"]["pass"], "complete candidate must pass")


def test_verif_blocks_on_unknown_dimension() -> None:
    """A never-evaluated dimension (unknown/not_run) must block — not a pass."""
    art = make_verif_base()
    art["dimensions"]["formal_quality"] = "not_run"
    r = run_gate("verif", art)
    assert_true(not r["pass"], "not_run dimension must block promotion")
    assert_true(not r["checks"]["signoff_dimensions_pass"]["pass"], "not_run must be explicit")


def test_verif_blocks_on_promotion_with_blockers() -> None:
    art = make_verif_base()
    art["promotion"] = "accepted"
    art["blockers"] = [{"code": "STALE_EVIDENCE"}]
    r = run_gate("verif", art)
    assert_true(not r["pass"], "accepted with non-empty blockers must fail")
    assert_true(not r["checks"]["promotion_accepted"]["pass"], "blockers present must be explicit")


def test_verif_blocks_on_incomplete_candidate() -> None:
    art = make_verif_base()
    art["candidate"] = {"verif_candidate_id": "VER-C0001"}  # missing rtl_candidate_id
    r = run_gate("verif", art)
    assert_true(not r["pass"], "candidate missing rtl_candidate_id must fail")
    assert_true(not r["checks"]["candidate_identity_present"]["pass"], "incomplete candidate explicit")


def test_neg008_must_prove_not_proven_blocks_when_formal_required() -> None:
    """NEG-008: profile marks formal required, a must-prove property is not proven → block."""
    art = make_verif_base()
    art["formal_required"] = True
    art["formal"] = {"ran": True, "must_prove_not_proven": 2}
    r = run_gate("verif", art)
    assert_true(not r["pass"], "unproven must-prove property under required-formal must block")
    assert_true(not r["checks"]["formal_required_satisfied"]["pass"], "must_prove gap explicit")


def test_verif_formal_required_passes_when_all_proven() -> None:
    art = make_verif_base()
    art["formal_required"] = True
    art["formal"] = {"ran": True, "must_prove_not_proven": 0}
    r = run_gate("verif", art)
    assert_true(r["pass"], "fully-proven must-prove set under required-formal must pass")


# ── Script-style shim (preserves the cadence-harness.json gateTests entry) ─

def _all_test_fns():
    return [obj for name, obj in sorted(globals().items()) if name.startswith("test_") and callable(obj)]


def main() -> int:
    failures = 0
    for fn in _all_test_fns():
        try:
            fn()
        except AssertionError as e:
            failures += 1
            print(f"FAIL {fn.__name__}: {e}", file=sys.stderr)
    if failures:
        print(f"{failures} gate_runner regression test(s) FAILED", file=sys.stderr)
        return 1
    print(f"gate_runner regression tests passed ({len(_all_test_fns())} cases)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
