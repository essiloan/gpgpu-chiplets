# SPDX-License-Identifier: MIT
"""test_rtl_stage0.py — deterministic unit tests for the bba-guru-rtl Stage-0
contract layer (schemas + .claude/scripts/rtl_*.py).

Mirrors tests/test_synth_stage0.py: each test drives one script — either as a
subprocess (CLI contract) or via a direct import of its pure functions
(SCRIPTS is on sys.path) — inside a tmp_path, and asserts on the typed JSON
result. No live EDA, no network. These tests pin the fail-closed semantics
that keep the RTL pipeline auditable:

  * profile schema + cross-axis consistency (release_claim ⇒ superlint/compile)
  * ownership manifest classify / check-write (unknown path ⇒ forbidden)
  * candidate seal → immutable digest → tamper detection
  * fan-in gate (5 gating stages, candidate-id agreement, blocking findings)
  * assemble → rtl_artifact.json lint_clean predicate

Run: .venv/bin/python -m pytest tests/test_rtl_stage0.py -q
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / ".claude" / "scripts"
SKILLS = ROOT / ".claude" / "skills"
SCHEMAS = ROOT / ".claude" / "schemas"
sys.path.insert(0, str(SCRIPTS))
PY = sys.executable
ROOT_STR = str(ROOT)


def _run(script: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([PY, str(SCRIPTS / script), *args],
                          capture_output=True, text=True, env=dict(os.environ))


# A schema-valid, consistency-clean baseline profile (formal-lint ⇒ superlint=formal,
# compile_elab=required). Individual tests mutate one axis to prove a rule fires.
_GOOD_PROFILE = {
    "syntax_style": "required",
    "compile_elab": "required",
    "superlint": "formal",
    "cdc_intent": "structural",
    "release_claim": "formal-lint",
}


# ── 1. rtl_profile: schema enum + cross-axis consistency ──────────────────────────────
def test_profile_good_is_valid():
    import validate_rtl_profile as vp  # noqa: PLC0415
    r = vp.validate_profile(dict(_GOOD_PROFILE))
    assert r["valid"] is True, r["reasons"]
    assert r["reasons"] == []


def test_profile_bad_enum_rejected():
    import validate_rtl_profile as vp  # noqa: PLC0415
    bad = dict(_GOOD_PROFILE, superlint="turbo")  # not in enum
    r = vp.validate_profile(bad)
    assert r["valid"] is False
    assert r["schema_errors"]  # enum violation surfaced


def test_profile_missing_required_rejected():
    import validate_rtl_profile as vp  # noqa: PLC0415
    bad = {k: v for k, v in _GOOD_PROFILE.items() if k != "release_claim"}
    r = vp.validate_profile(bad)
    assert r["valid"] is False
    assert any("release_claim" in e for e in r["schema_errors"])


def test_profile_formal_lint_requires_formal_superlint():
    import validate_rtl_profile as vp  # noqa: PLC0415
    # schema-valid enums, but release_claim=formal-lint with superlint=structural is inconsistent
    bad = dict(_GOOD_PROFILE, superlint="structural")
    r = vp.validate_profile(bad)
    assert r["valid"] is False
    assert any("formal-lint requires superlint=formal" in e for e in r["consistency_errors"])


def test_profile_structural_lint_requires_compile_elab_required():
    import validate_rtl_profile as vp  # noqa: PLC0415
    bad = {
        "syntax_style": "required", "compile_elab": "disabled",
        "superlint": "structural", "cdc_intent": "inventory",
        "release_claim": "structural-lint",
    }
    r = vp.validate_profile(bad)
    assert r["valid"] is False
    assert any("compile_elab=required" in e for e in r["consistency_errors"])


def test_profile_cli_exit_code_reflects_validity():
    r_ok = _run("validate_rtl_profile.py", "--json", json.dumps(_GOOD_PROFILE))
    assert r_ok.returncode == 0, r_ok.stderr
    r_bad = _run("validate_rtl_profile.py", "--json",
                 json.dumps(dict(_GOOD_PROFILE, superlint="structural")))
    assert r_bad.returncode != 0


# ── 2. rtl_ownership: classify + check-write (fail-closed) ────────────────────────────
def _ownership_manifest() -> dict:
    """A manifest with one writable scoped set, one authorized set, one frozen set."""
    return {
        "schema_version": "1.0.0",
        "manifest_id": "OWN-0001",
        "design_name": "demo",
        "source_sets": [
            {"set_id": "impl", "name": "package sources", "path_glob": "rtl/m*/**",
             "permission": "scoped-write", "owner_role": "implementer"},
            {"set_id": "top", "name": "integration top", "path_glob": "rtl/top/**",
             "permission": "authorized-write", "owner_role": "integrator"},
            {"set_id": "frozen", "name": "frozen GPU core", "path_glob": "rtl/gpgpu/**",
             "permission": "read-only-exact-digest", "expected_digest": None,
             "owner_role": "none"},
        ],
    }


def test_ownership_scoped_write_allowed():
    import rtl_ownership as own  # noqa: PLC0415
    r = own.check_write(_ownership_manifest(), "rtl/m01/src/foo.sv", ROOT)
    assert r["writable"] is True
    assert r["set_id"] == "impl"


def test_ownership_frozen_write_forbidden():
    import rtl_ownership as own  # noqa: PLC0415
    r = own.check_write(_ownership_manifest(), "rtl/gpgpu/top/GPU.sv", ROOT)
    assert r["writable"] is False
    assert "not writable" in r["reason"]


def test_ownership_unknown_path_fails_closed():
    import rtl_ownership as own  # noqa: PLC0415
    # A path no source set matches must be forbidden, never silently allowed.
    r = own.check_write(_ownership_manifest(), "scripts/rogue.py", ROOT)
    assert r["writable"] is False
    assert "fail-closed" in r["reason"]


def test_ownership_cli_check_write_exit_codes(tmp_path):
    man = tmp_path / "own.json"
    man.write_text(json.dumps(_ownership_manifest()))
    ok = subprocess.run(
        [PY, str(SCRIPTS / "rtl_ownership.py"), "check-write", "rtl/m01/src/foo.sv",
         "--manifest", str(man), "--base", ROOT_STR],
        capture_output=True, text=True)
    assert ok.returncode == 0, ok.stderr
    bad = subprocess.run(
        [PY, str(SCRIPTS / "rtl_ownership.py"), "check-write", "rtl/gpgpu/top/GPU.sv",
         "--manifest", str(man), "--base", ROOT_STR],
        capture_output=True, text=True)
    assert bad.returncode != 0


# ── 3. rtl_candidate: seal → immutable digest → tamper detection ──────────────────────
def _seal_candidate(tmp_path: Path):
    """Seal a two-file candidate under an isolated tmp root; return (root, design, manifest)."""
    import rtl_candidate as rc  # noqa: PLC0415
    design = "demo"
    src = tmp_path / "rtl"
    (src / "m00" / "src").mkdir(parents=True)
    (src / "m01" / "src").mkdir(parents=True)
    (src / "m00" / "src" / "a.sv").write_text("module a(); endmodule\n")
    (src / "m01" / "src" / "b.sv").write_text("module b(); endmodule\n")
    man = rc.seal(tmp_path, design,
                  sources=[str(src / "m00" / "src" / "a.sv"), str(src / "m01" / "src" / "b.sv")],
                  mas_set_id="MAS-0001", src_root=str(tmp_path))
    return tmp_path, design, man


def test_candidate_seal_is_deterministic_and_immutable(tmp_path):
    import rtl_candidate as rc  # noqa: PLC0415
    root, design, man = _seal_candidate(tmp_path)
    assert man["rtl_candidate_id"].startswith("RTL-C")
    assert man["immutable"] is True
    assert man["file_count"] == 2
    # digest is order-independent: same content + mas_set_id → same digest.
    # The digest key is the relpath with the leading "src/" stripped (see verify_integrity).
    entries = [(f["path"][len("src/"):] if f["path"].startswith("src/") else f["path"],
                f["sha256"]) for f in man["files"]]
    d_fwd = rc.compute_candidate_digest(entries, "MAS-0001")
    d_rev = rc.compute_candidate_digest(list(reversed(entries)), "MAS-0001")
    assert d_fwd == d_rev == man["candidate_digest"]


def test_candidate_verify_integrity_clean(tmp_path):
    import rtl_candidate as rc  # noqa: PLC0415
    root, design, man = _seal_candidate(tmp_path)
    v = rc.verify_integrity(root, design, man["rtl_candidate_id"])
    assert v["immutable"] is True
    assert v["reason"] is None
    assert v["digest_match"] is True


def test_candidate_tamper_is_detected(tmp_path):
    import rtl_candidate as rc  # noqa: PLC0415
    root, design, man = _seal_candidate(tmp_path)
    cid = man["rtl_candidate_id"]
    cbase = root / "designs" / design / "rtl" / "candidates" / cid
    sealed = cbase / man["files"][0]["path"]  # e.g. .../src/rtl/m00/src/a.sv
    sealed.write_text("module a(); wire tampered; endmodule\n")  # mutate a sealed byte
    v = rc.verify_integrity(root, design, cid)
    assert v["immutable"] is False
    assert v["reason"] == "CANDIDATE_TAMPERED"
    assert v["file_mismatches"]


def test_candidate_missing_reports_not_found(tmp_path):
    import rtl_candidate as rc  # noqa: PLC0415
    v = rc.verify_integrity(tmp_path, "demo", "RTL-C9999")
    assert v["immutable"] is False
    assert v["reason"] == "CANDIDATE_NOT_FOUND"


# ── 4. validate_rtl_fanin: 5-stage gate (fail-closed) ─────────────────────────────────
_RC = "RTL-C-0007"
_IDS = {"mas_set_id": "MAS-0001", "ownership_manifest_id": "OWN-0001",
        "compile_profile_id": "CP-0001"}
# structural-lint floor = superlint-structural, matched by the fixture grades below.
_FANIN_PROFILE = {"release_claim": "structural-lint"}


def _clean_reports() -> dict:
    """Five gating-stage reports that should pass fan-in: all status=pass, candidate-id
    agreement across integration/static/review, consistent input ids, no blocking finding."""
    return {
        "contract": {"stage": "contract", "status": "pass", "input_ids": dict(_IDS),
                     "design_name": "demo",
                     "compile_profile_id": "CP-0001", "evidence_grade": "superlint-structural"},
        "implementation": {"stage": "implementation", "status": "pass",
                           "input_ids": dict(_IDS), "evidence_grade": "superlint-structural"},
        "integration": {"stage": "integration", "status": "pass", "rtl_candidate_id": _RC,
                        "design_name": "demo", "top_module": "demo_top",
                        "file_list_path": "file_list.f",
                        "hierarchy_summary": {"modules": [{"name": "demo_top", "file": "demo_top.sv"}]},
                        "input_ids": dict(_IDS), "evidence_grade": "superlint-structural"},
        "static": {"stage": "static", "status": "pass", "rtl_candidate_id": _RC,
                   "input_ids": dict(_IDS), "evidence_grade": "superlint-structural",
                   "static_status": {"compile_elab": "pass", "superlint": "pass",
                                     "blocking_findings": 0}},
        "review": {"stage": "review", "status": "pass", "rtl_candidate_id": _RC,
                   "input_ids": dict(_IDS), "evidence_grade": "superlint-structural",
                   "findings": [], "review_status": {"blocking_findings": 0}},
    }


def test_fanin_clean_is_valid():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    r = vf.check_fanin(_clean_reports(), _FANIN_PROFILE)
    assert r["valid"] is True, r["reasons"]


def test_fanin_missing_stage_rejected():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    del reps["static"]
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False
    assert any("static" in reason for reason in r["reasons"])


def test_fanin_non_pass_status_rejected():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["review"]["status"] = "tool_error"
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False


def test_fanin_candidate_id_mismatch_rejected():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["static"]["rtl_candidate_id"] = "RTL-C-9999"  # drift from integration seal
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False
    assert any("candidate_id" in c["name"] and not c["pass"] for c in r["checks"])


def test_fanin_blocking_review_finding_rejected():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["review"]["findings"] = [{"finding_id": "R-1", "blocking": True}]
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False
    assert any("blocking" in reason.lower() for reason in r["reasons"])


def test_fanin_exact_byte_mismatch_rejected():
    """When a release report records a candidate_sha256 that is NOT among the promoted
    output shas, exact-byte promotion must fail (D18 — a mismatched promote is not a pass)."""
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["release"] = {
        "stage": "release", "status": "pass", "rtl_candidate_id": _RC,
        "input_ids": dict(_IDS), "evidence_grade": "superlint-structural",
        "candidate_sha256": "a" * 64,
        "promoted_outputs": [{"path": "rtl_artifact.json", "sha256": "b" * 64}],
    }
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False
    assert any(c["name"] == "exact_byte_promotion" and not c["pass"] for c in r["checks"])


def test_fanin_exact_byte_match_passes():
    """A release report whose candidate_sha256 IS among the promoted shas passes exact-byte."""
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["release"] = {
        "stage": "release", "status": "pass", "rtl_candidate_id": _RC,
        "input_ids": dict(_IDS), "evidence_grade": "superlint-structural",
        "candidate_sha256": "c" * 64,
        "promoted_outputs": [{"path": "rtl_artifact.json", "sha256": "c" * 64}],
    }
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert any(c["name"] == "exact_byte_promotion" and c["pass"] for c in r["checks"])



def test_fanin_input_id_drift_rejected():
    import validate_rtl_fanin as vf  # noqa: PLC0415
    reps = _clean_reports()
    reps["static"]["input_ids"]["mas_set_id"] = "MAS-XXXX"
    r = vf.check_fanin(reps, _FANIN_PROFILE)
    assert r["valid"] is False


# ── 5. assemble_rtl_report: lint_clean predicate + rtl_artifact.json shape ────────────
def _write_reports_dir(tmp_path: Path, reports: dict) -> Path:
    """Write each stage report to reports_dir/rtl_<stage>_report.json (the on-disk layout
    _load_reports globs for)."""
    d = tmp_path / "reports"
    d.mkdir()
    for stage, rec in reports.items():
        (d / f"rtl_{stage}_report.json").write_text(json.dumps(rec))
    return d


def _assemble(tmp_path: Path, reports: dict):
    """Run aggregate() and return (summary, artifact). aggregate writes the artifact to
    out_path (already schema-validated internally) and returns a summary dict."""
    import assemble_rtl_report as ar  # noqa: PLC0415
    d = _write_reports_dir(tmp_path, reports)
    out = tmp_path / "rtl_artifact.json"
    summary = ar.aggregate(d, out, _FANIN_PROFILE)
    artifact = json.loads(out.read_text())
    return summary, artifact


def test_assemble_lint_clean_true_on_clean_reports(tmp_path):
    summary, art = _assemble(tmp_path, _clean_reports())
    assert summary["lint_clean"] is True
    assert art["lint_clean"] is True
    assert art["rtl_candidate_id"] == _RC
    assert art["static_status"]["compile_elab"] == "pass"
    assert art["static_status"]["superlint"] == "pass"
    assert art["review_status"]["blocking_findings"] == 0


def test_assemble_lint_clean_false_on_compile_fail(tmp_path):
    reps = _clean_reports()
    reps["static"]["static_status"]["compile_elab"] = "fail"
    summary, art = _assemble(tmp_path, reps)
    assert art["lint_clean"] is False


def test_assemble_lint_clean_false_on_blocking_review(tmp_path):
    reps = _clean_reports()
    reps["review"]["review_status"]["blocking_findings"] = 2
    summary, art = _assemble(tmp_path, reps)
    assert art["lint_clean"] is False
    assert art["review_status"]["blocking_findings"] == 2


def test_assemble_validates_against_schema(tmp_path):
    """assemble writes an rtl_artifact.json that must validate against the schema (aggregate
    validates internally before writing, so a successful write is itself the proof; we
    re-validate here to pin the contract independently)."""
    import jsonschema  # noqa: PLC0415
    _summary, art = _assemble(tmp_path, _clean_reports())
    schema = json.loads((SCHEMAS / "rtl_artifact.schema.json").read_text())
    jsonschema.Draft7Validator(schema).validate(art)  # raises on violation


# ── 6. rtl_workgraph: Gap-B seam (judged assignment) + degradation guard ──────────────
def _wg_manifest() -> dict:
    """3 writable units + 1 frozen — the shape a real ownership manifest carries."""
    return {
        "schema_version": "1.0.0", "manifest_id": "OWN-WG", "design_name": "demo",
        "source_sets": [
            {"set_id": "clock", "name": "clock", "path_glob": "rtl/clock/**",
             "permission": "scoped-write", "owner_role": "implementer"},
            {"set_id": "ctrl", "name": "ctrl", "path_glob": "rtl/ctrl/**",
             "permission": "scoped-write", "owner_role": "implementer"},
            {"set_id": "top", "name": "top", "path_glob": "rtl/top/**",
             "permission": "authorized-write", "owner_role": "integrator"},
            {"set_id": "frozen", "name": "frozen", "path_glob": "rtl/gpgpu/**",
             "permission": "read-only-exact-digest", "owner_role": "none"},
        ],
    }


def _wg_mas() -> dict:
    """Real MAS module shape: name/interface/reuse only — NO path, NO depends_on."""
    return {"design_name": "demo", "modules": [
        {"name": "clock_reset_manager", "interface": "x", "reuse": "none"},
        {"name": "csr_block", "interface": "x", "reuse": "none"},
        {"name": "gpgpu_wrapper", "interface": "x", "reuse": "none"},
    ]}


def test_workgraph_degrades_loud_without_assignment(tmp_path):
    """Real MAS (no path/depends_on) + no assignment MUST flag degraded, never silently
    ship a 1-package flow (Gap B)."""
    import rtl_workgraph as wg  # noqa: PLC0415
    (tmp_path / "own.json").write_text(json.dumps(_wg_manifest()))
    (tmp_path / "mas.json").write_text(json.dumps(_wg_mas()))
    r = wg.build(tmp_path / "mas.json", tmp_path / "own.json", tmp_path, "demo", tmp_path / "wp")
    assert r["package_count"] == 1
    assert r["degraded"] is True
    assert r["assignment_used"] is False
    assert r["degradation_reason"]


def test_workgraph_fans_out_on_judged_assignment(tmp_path):
    """A judged module→unit assignment fans out to disjoint packages with a correct DAG (Gap B)."""
    import rtl_workgraph as wg  # noqa: PLC0415
    (tmp_path / "own.json").write_text(json.dumps(_wg_manifest()))
    (tmp_path / "mas.json").write_text(json.dumps(_wg_mas()))
    asg = {"assignments": {
        "clock_reset_manager": {"set_id": "clock"},
        "csr_block": {"set_id": "ctrl", "depends_on": ["clock_reset_manager"]},
        "gpgpu_wrapper": {"set_id": "top", "depends_on": ["csr_block"]},
    }}
    (tmp_path / "asg.json").write_text(json.dumps(asg))
    r = wg.build(tmp_path / "mas.json", tmp_path / "own.json", tmp_path, "demo",
                 tmp_path / "wp", assignment_path=tmp_path / "asg.json")
    assert r["package_count"] == 3
    assert r["degraded"] is False
    assert r["assignment_used"] is True
    assert r["topological_order"] == ["WP-clock", "WP-ctrl", "WP-top"]
    edges = {p["package_id"]: p["depends_on"] for p in r["packages"]}
    assert edges["WP-ctrl"] == ["WP-clock"]
    assert edges["WP-top"] == ["WP-ctrl"]


def test_validate_assignment_accepts_good_judgment(tmp_path):
    """A schema-valid assignment whose set_ids are all writable + deps are real modules passes."""
    import rtl_workgraph as wg  # noqa: PLC0415
    (tmp_path / "own.json").write_text(json.dumps(_wg_manifest()))
    (tmp_path / "mas.json").write_text(json.dumps(_wg_mas()))
    asg = {"assignments": {
        "clock_reset_manager": {"set_id": "clock"},
        "csr_block": {"set_id": "ctrl", "depends_on": ["clock_reset_manager"]},
        "gpgpu_wrapper": {"set_id": "top"},
    }}
    (tmp_path / "asg.json").write_text(json.dumps(asg))
    r = wg.validate_assignment(tmp_path / "asg.json", tmp_path / "own.json",
                               tmp_path / "mas.json", tmp_path)
    assert r["typed_status"] == "pass"
    assert r["errors"] == []
    assert r["uncovered_modules"] == []


def test_validate_assignment_rejects_nonwritable_set_and_ghost_module(tmp_path):
    """A set_id that is not a writable manifest set, a non-MAS key, and a ghost depends_on
    all fail closed (a bad judgment must not silently reach build)."""
    import rtl_workgraph as wg  # noqa: PLC0415
    (tmp_path / "own.json").write_text(json.dumps(_wg_manifest()))
    (tmp_path / "mas.json").write_text(json.dumps(_wg_mas()))
    asg = {"assignments": {
        "clock_reset_manager": {"set_id": "frozen"},          # read-only, not writable
        "csr_block": {"set_id": "ctrl", "depends_on": ["ghost"]},  # ghost dep
        "not_a_module": {"set_id": "clock"},                   # not in MAS
    }}
    (tmp_path / "asg.json").write_text(json.dumps(asg))
    r = wg.validate_assignment(tmp_path / "asg.json", tmp_path / "own.json",
                               tmp_path / "mas.json", tmp_path)
    assert r["typed_status"] == "fail"
    joined = " ".join(r["errors"])
    assert "frozen" in joined and "writable" in joined
    assert "ghost" in joined
    assert "not_a_module" in joined
    assert "gpgpu_wrapper" in r["uncovered_modules"]


def test_validate_assignment_flags_self_dependency(tmp_path):
    """A module that depends on itself is a cycle-seed and must fail."""
    import rtl_workgraph as wg  # noqa: PLC0415
    (tmp_path / "own.json").write_text(json.dumps(_wg_manifest()))
    (tmp_path / "mas.json").write_text(json.dumps(_wg_mas()))
    asg = {"assignments": {"csr_block": {"set_id": "ctrl", "depends_on": ["csr_block"]}}}
    (tmp_path / "asg.json").write_text(json.dumps(asg))
    r = wg.validate_assignment(tmp_path / "asg.json", tmp_path / "own.json",
                               tmp_path / "mas.json", tmp_path)
    assert r["typed_status"] == "fail"
    assert any("depends_on itself" in e for e in r["errors"])


# ── 7. rtl_preflight: Gap-D clock/reset bridge (both MAS shapes) ───────────────────────
def test_clock_reset_inline_shape():
    """gpgpu shape: reset inline on each clock_domains[] entry; same-freq roots stay async."""
    import rtl_preflight as pf  # noqa: PLC0415
    mas = {"clock_domains": [
        {"name": "clk_sys", "freq_mhz": 500.0, "reset": "rst_sys_n"},
        {"name": "clk_mem", "freq_mhz": 500.0, "reset": "rst_mem_n"},
    ]}
    d = pf.extract_clock_reset_domains(mas)
    assert [c["reset"] for c in d] == ["rst_sys_n", "rst_mem_n"]
    assert all(c["polarity"] == "active_low" for c in d)
    # two nominal-500 MHz roots are NOT assumed synchronous — each its own async group
    assert d[0]["async_group"] != d[1]["async_group"]


def test_clock_reset_positional_sidecar_shape():
    """chiplet_example shape: reset_domains[] is a list[str] positionally parallel to clocks."""
    import rtl_preflight as pf  # noqa: PLC0415
    mas = {"clock_domains": [{"name": "core_clk", "freq_mhz": 1000},
                             {"name": "csr_clk", "freq_mhz": 500}],
           "reset_domains": ["core_rst_n", "csr_rst_n"]}
    d = pf.extract_clock_reset_domains(mas)
    assert [c["reset"] for c in d] == ["core_rst_n", "csr_rst_n"]


def test_clock_reset_positional_ignored_on_length_mismatch():
    """A reset_domains list that does not line up 1:1 must NOT be mis-paired (fail-safe)."""
    import rtl_preflight as pf  # noqa: PLC0415
    mas = {"clock_domains": [{"name": "a", "freq_mhz": 1}, {"name": "b", "freq_mhz": 2}],
           "reset_domains": ["only_one_rst_n"]}
    d = pf.extract_clock_reset_domains(mas)
    assert [c["reset"] for c in d] == [None, None]


def test_clock_reset_async_group_from_io_timing():
    """Explicit io_timing.asynchronous_clock_groups[] overrides the per-clock default."""
    import rtl_preflight as pf  # noqa: PLC0415
    mas = {"clock_domains": [{"name": "clk_a", "freq_mhz": 500},
                             {"name": "clk_b", "freq_mhz": 500}],
           "io_timing": {"asynchronous_clock_groups": [
               {"name": "grpX", "clocks": ["clk_a", "clk_b"]}]}}
    d = pf.extract_clock_reset_domains(mas)
    assert d[0]["async_group"] == "grpX"
    assert d[1]["async_group"] == "grpX"
