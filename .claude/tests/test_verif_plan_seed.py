#!/home/s8/Babel/.venv/bin/python
"""Deterministic, pytest-free fixture suite for the verification plan-seed producer
(generate_verification_plan_seed.py) and its repaired consumer (compile_plan.py).

Phase 4 of an authorized arch/MAS successor round (after HV-EMIT-01 / HV-SEED-01). Proves the
producer projects a schema-valid, deterministic seed from the sealed PRD/MAS authorities and
fails-closed on every count / duplicate / ownership / work-package / first-fault mutation, and
that compile_plan consumes the RELEASED seed into all 81 requirements + 6 work packages while
rejecting stale / hand-edited / markdown-only / schema-unknown / empty seeds instead of silently
emitting a 0-requirement "pass".

Non-vacuity: N5/N8/N9/N12 are PAIRED — the mutated authority is rejected AND the same harness
with the mutation reverted is accepted, proving each check discriminates.

Binding note: the seed's source_authorities record sha256 BY PATH; compile_plan re-hashes those
exact paths. So the compile_plan positive/hash cases generate the seed against the REAL on-disk
authority paths (binding passes), while producer mutation cases copy+mutate authorities in a
tempdir and point the producer at the copies.

Run: $BB_CAD_PYTHON .claude/tests/test_verif_plan_seed.py
Exit 0 = every check behaved as expected; non-zero = a check regressed (real bug or expectation).
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = os.environ.get("BB_CAD_PYTHON", "/home/s8/Babel/.venv/bin/python")
VSCRIPTS = ROOT / ".claude" / "scripts" / "verification"
SCHEMAS = ROOT / ".claude" / "schemas"

GEN = VSCRIPTS / "generate_verification_plan_seed.py"
CP = VSCRIPTS / "compile_plan.py"
EMITTER_TEST = ROOT / ".claude" / "tests" / "test_verif_stage_emitter.py"

# real, sealed authority inputs (golden baseline)
DESIGN = "gpgpu_chiplets"
DDIR = ROOT / "designs" / DESIGN
TRACE = DDIR / "mas" / "requirement_traceability_mas.json"
TABLE = DDIR / "mas" / "verification_plan_assignment_table.json"
FIRST_FAULT = DDIR / "mas" / "interfaces" / "first_fault_event.yaml"
PROFILE = DDIR / "verification" / "runs" / "run-1784719085" / "contract" / "profile.json"
MAS = DDIR / "mas" / "mas.json"
RTL_MANIFEST = DDIR / "rtl" / "candidates" / "RTL-C-0024" / "manifest.json"
RTL_SRC_ROOT = DDIR / "rtl" / "candidates" / "RTL-C-0024"

WP_ENUM = {"WP-SYS", "WP-LINK", "WP-COMPUTE", "WP-CTRL", "WP-DRAM", "WP-CLK"}

_results: list[tuple[str, bool, str]] = []
_tmpdirs: list[str] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


def _run(script: Path, *args: str):
    proc = subprocess.run([PY, str(script), *args], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr


def _mkdtemp() -> Path:
    d = tempfile.mkdtemp(prefix="verif_seed_")
    _tmpdirs.append(d)
    return Path(d)


def _parse(so: str, se: str) -> dict:
    """Producer prints {"ok":true,...} to stdout on rc0, {"ok":false,...} to stderr on rc2.
    compile_plan prints its JSON verdict to stdout. Return the first parseable JSON object."""
    for blob in (so, se):
        blob = (blob or "").strip()
        if blob:
            try:
                return json.loads(blob)
            except json.JSONDecodeError:
                continue
    return {}


def _gen(out_dir: Path, *, trace: Path = TRACE, table: Path = TABLE,
         first_fault: Path = FIRST_FAULT, profile: Path = PROFILE,
         arch_release: str = "ARCH-R-0004", predecessor: str = "ARCH-R-0003",
         mas_set_id: str = "mas-fa77ab3aa8878954ccf5555c",
         extra: tuple[str, ...] = ()):
    """Run the producer. Returns (rc, parsed, out_json_path, out_md_path)."""
    oj = out_dir / "verification_plan_seed.json"
    om = out_dir / "verif_plan_seed.md"
    rc, so, se = _run(GEN, "--design", DESIGN, "--traceability", str(trace),
                      "--assignment-table", str(table), "--first-fault", str(first_fault),
                      "--profile", str(profile), "--architecture-release", arch_release,
                      "--predecessor", predecessor, "--mas-set-id", mas_set_id,
                      "--out-json", str(oj), "--out-md", str(om), *extra)
    return rc, _parse(so, se), oj, om


def _compile(seed: Path, *, trace: Path = TRACE, out_dir: Path | None = None):
    """Run compile_plan against a seed bound to the REAL authorities. Returns
    (rc, parsed_verdict, plan_dict_or_None)."""
    d = out_dir if out_dir is not None else _mkdtemp()
    out_plan = d / "verification_plan.json"
    out_wp = d / "work_packages.json"
    rc, so, se = _run(CP, "--profile", str(PROFILE), "--plan-seed", str(seed),
                      "--traceability", str(trace), "--mas", str(MAS),
                      "--rtl-manifest", str(RTL_MANIFEST), "--src-root", str(RTL_SRC_ROOT),
                      "--out-plan", str(out_plan), "--out-work-packages", str(out_wp))
    verdict = _parse(so, se)
    plan = json.loads(out_plan.read_text()) if out_plan.is_file() else None
    return rc, verdict, plan


def _validates(seed: dict) -> bool:
    import jsonschema
    schema = json.loads((SCHEMAS / "verification_plan_seed.schema.json").read_text())
    try:
        jsonschema.Draft7Validator(schema).validate(seed)
        return True
    except jsonschema.ValidationError:
        return False


def _copy_authorities(d: Path):
    """Copy the four authorities into d so mutations never touch the originals."""
    tr = d / "trace.json"; shutil.copy(TRACE, tr)
    tb = d / "table.json"; shutil.copy(TABLE, tb)
    ff = d / "first_fault.yaml"; shutil.copy(FIRST_FAULT, ff)
    pf = d / "profile.json"; shutil.copy(PROFILE, pf)
    return tr, tb, ff, pf


def _errs(verdict: dict) -> str:
    return " | ".join(verdict.get("errors", []) or [])


# ══════════════════════════════ POSITIVE ══════════════════════════════════════
def test_p1_producer_schema_valid() -> None:
    """P1: producer emits rc=0 schema-valid seed from the real authorities; 81 reqs, 14 ff."""
    d = _mkdtemp()
    rc, parsed, oj, _om = _gen(d)
    seed = json.loads(oj.read_text()) if oj.is_file() else {}
    _check("P1_producer_rc0", rc == 0 and parsed.get("ok") is True,
           f"rc={rc} parsed={parsed}")
    _check("P1_reports_81_reqs_14_ff",
           parsed.get("requirements") == 81 and parsed.get("first_fault_producers") == 14,
           f"reqs={parsed.get('requirements')} ff={parsed.get('first_fault_producers')}")
    _check("P1_seed_schema_valid", bool(seed) and _validates(seed))
    _check("P1_counts_conserved",
           seed.get("counts", {}).get("requirements") == 81
           and len(seed.get("requirements", [])) == 81
           and seed.get("counts", {}).get("work_packages") == 6,
           f"counts={seed.get('counts')}")


def test_p2_deterministic() -> None:
    """P2: run twice against identical authorities -> byte-identical JSON + identical content_hash."""
    d1 = _mkdtemp(); rc1, p1, oj1, _ = _gen(d1)
    d2 = _mkdtemp(); rc2, p2, oj2, _ = _gen(d2)
    b1 = oj1.read_bytes() if oj1.is_file() else b""
    b2 = oj2.read_bytes() if oj2.is_file() else b""
    _check("P2_byte_identical_json", rc1 == 0 and rc2 == 0 and b1 == b2 and bool(b1),
           f"len1={len(b1)} len2={len(b2)} equal={b1 == b2}")
    _check("P2_identical_content_hash",
           bool(p1.get("content_hash")) and p1.get("content_hash") == p2.get("content_hash"),
           f"{p1.get('content_hash')} vs {p2.get('content_hash')}")


def test_p3_md_matches_json() -> None:
    """P3: the .md is a faithful VIEW of the JSON — exactly 81 SYS rows, embeds the content_hash
    prefix, and its first-fault producer/leg counts match the JSON."""
    d = _mkdtemp(); rc, parsed, oj, om = _gen(d)
    seed = json.loads(oj.read_text()) if oj.is_file() else {}
    md = om.read_text() if om.is_file() else ""
    sys_rows = re.findall(r"^\| SYS-\d{3} ", md, re.MULTILINE)
    _check("P3_md_has_81_sys_rows", rc == 0 and len(sys_rows) == 81,
           f"rows={len(sys_rows)}")
    ch = seed.get("content_hash", "")
    _check("P3_md_embeds_content_hash", bool(ch) and (ch[:16] in md),
           f"hash_prefix={ch[:16]} present={ch[:16] in md}")
    ff = seed.get("first_fault", {})
    # md summary line: "- N producers / M legs / 168-bit envelope"
    m = re.search(r"-\s*(\d+)\s+producers\s*/\s*(\d+)\s+legs\s*/\s*(\d+)-bit", md)
    md_prod = int(m.group(1)) if m else -1
    md_legs = int(m.group(2)) if m else -1
    _check("P3_md_ff_counts_match_json",
           bool(m) and md_prod == ff.get("producer_count") == 14
           and md_legs == ff.get("leg_count") == 7,
           f"md=({md_prod},{md_legs}) json=({ff.get('producer_count')},{ff.get('leg_count')})")


def test_p4_compile_plan_positive() -> None:
    """P4: compile_plan against the released seed -> 81 reqs + all 6 work packages;
    diagnostics input==output==81, dropped==0, dup==0, schema 'verification_plan_seed/'."""
    d = _mkdtemp(); rc_g, _p, oj, _ = _gen(d)
    rc, verdict, plan = _compile(oj)
    _check("P4_compile_valid", rc_g == 0 and rc == 0 and verdict.get("valid") is True,
           f"gen_rc={rc_g} rc={rc} errors={_errs(verdict)}")
    reqs = plan.get("requirements", []) if plan else []
    wps = {w.get("package_id") for w in (plan.get("work_packages", []) if plan else [])}
    _check("P4_81_reqs_6_wps", len(reqs) == 81 and wps == WP_ENUM,
           f"reqs={len(reqs)} wps={sorted(wps)}")
    diag = (plan or {}).get("diagnostics", {})
    _check("P4_diagnostics_conserved",
           diag.get("input_count") == 81 and diag.get("output_count") == 81
           and diag.get("dropped_count") == 0 and diag.get("duplicate_count") == 0
           and str(diag.get("selected_schema_version", "")).startswith("verification_plan_seed/"),
           f"diag={diag}")


def test_p5_scenarios_and_ff_matrix() -> None:
    """P5: >=6 E2E scenarios and the full 14-producer first-fault matrix are present in the seed."""
    d = _mkdtemp(); rc, _p, oj, _ = _gen(d)
    seed = json.loads(oj.read_text()) if oj.is_file() else {}
    e2e = seed.get("e2e_scenarios", [])
    ff = seed.get("first_fault", {})
    prods = {p.get("module") for p in ff.get("producers", [])}
    expected = {"M02", "M04", "M06", "M07", "M08", "M09", "M10",
                "M11", "M12", "M13", "M14", "M16", "M17", "M18"}
    _check("P5_e2e_scenarios_present", rc == 0 and len(e2e) >= 6, f"e2e={len(e2e)}")
    _check("P5_14_producer_matrix",
           prods == expected and ff.get("producer_count") == 14 and ff.get("leg_count") == 7,
           f"producers={sorted(prods)} legs={ff.get('leg_count')}")


def test_p6_emitter_pipeline_still_green() -> None:
    """P6: the upstream HV-EMIT-01 report pipeline still passes — run its fixture suite and
    assert TOTAL 42/42, rc=0 (this round did not regress it)."""
    rc, so, se = _run(EMITTER_TEST)
    m = re.search(r"TOTAL:\s*(\d+)/(\d+)\s+checks passed", so + se)
    passed = int(m.group(1)) if m else -1
    total = int(m.group(2)) if m else -1
    _check("P6_emitter_42_of_42",
           rc == 0 and passed == 42 and total == 42,
           f"rc={rc} total={passed}/{total}")


# ══════════════════════════════ NEGATIVE (compile_plan consumer) ══════════════
def test_n1_missing_seed() -> None:
    """N1: --plan-seed path that doesn't exist -> rc=1 MISSING_INPUT load error, NOT a 0-req pass."""
    missing = _mkdtemp() / "no_such_seed.json"
    rc, verdict, plan = _compile(missing)
    _check("N1_missing_seed_rejected",
           rc == 1 and verdict.get("valid") is False and plan is None
           and any("MISSING_INPUT" in e for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)} plan={plan is not None}")


def test_n2_markdown_only_seed() -> None:
    """N2: point --plan-seed at the generated .md (not JSON) -> rejected (MALFORMED_JSON),
    never a silent empty plan."""
    d = _mkdtemp(); rc_g, _p, _oj, om = _gen(d)
    rc, verdict, plan = _compile(om)
    _check("N2_markdown_seed_rejected",
           rc_g == 0 and rc == 1 and verdict.get("valid") is False and plan is None
           and any("MALFORMED_JSON" in e for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)} plan={plan is not None}")


def test_n3_stale_run_local_seed() -> None:
    """N3a: generate a valid seed against tempdir authority COPIES, then flip a byte in one copy
    -> compile_plan SEED_AUTHORITY_STALE. N3b: edit a seed field without recomputing content_hash
    -> SEED_CONTENT_HASH_MISMATCH."""
    # N3a: gen against copies so we can safely mutate one copy after generation
    d = _mkdtemp()
    tr, tb, ff, pf = _copy_authorities(d)
    rc_g, _p, oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    ff.write_text(ff.read_text() + "\n# byte-flip after generation\n")
    # compile_plan re-hashes the seed's recorded source_authorities paths (= the copies)
    rc, verdict, plan = _compile(oj, trace=tr)
    _check("N3a_stale_authority_rejected",
           rc_g == 0 and rc == 1 and verdict.get("valid") is False and plan is None
           and any("SEED_AUTHORITY_STALE" in e for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)}")
    # N3b: hand-edit a field in a seed bound to the REAL authorities, keep stored content_hash
    d2 = _mkdtemp(); rc_g2, _p2, oj2, _ = _gen(d2)
    seed = json.loads(oj2.read_text()); seed["mas_set_id"] = "TAMPERED-BY-HAND"
    tampered = d2 / "tampered_seed.json"; tampered.write_text(json.dumps(seed, indent=2))
    rc2, verdict2, plan2 = _compile(tampered)
    _check("N3b_content_hash_mismatch_rejected",
           rc_g2 == 0 and rc2 == 1 and verdict2.get("valid") is False and plan2 is None
           and any("SEED_CONTENT_HASH_MISMATCH" in e for e in verdict2.get("errors", [])),
           f"rc={rc2} errors={_errs(verdict2)}")


def test_n4_canonical_items_need_seed() -> None:
    """N4: feed ONLY canonical traceability items[] with NO released seed requirements[]
    -> REQ_SCHEMA_NEEDS_SEED, NOT a silent 0-requirement pass."""
    d = _mkdtemp(); empty_seed = d / "empty_seed.json"
    empty_seed.write_text(json.dumps({}))
    rc, verdict, plan = _compile(empty_seed, trace=TRACE)
    _check("N4_canonical_needs_seed_rejected",
           rc == 1 and verdict.get("valid") is False and plan is None
           and any("REQ_SCHEMA_NEEDS_SEED" in e for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)}")


# ══════════════════════════════ NEGATIVE (producer mutations) ═════════════════
def test_n5_80_of_81_requirements() -> None:
    """N5 (paired): delete one SYS row -> producer REQUIREMENT_COUNT / REQUIREMENT_ID_GAP (rc=2);
    control: unmutated copy -> rc=0."""
    d = _mkdtemp(); tr, tb, ff, pf = _copy_authorities(d)
    trace = json.loads(tr.read_text())
    trace["items"] = [i for i in trace["items"] if i.get("requirement_id") != "SYS-001"]
    tr.write_text(json.dumps(trace))
    rc, parsed, _oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    _check("N5_mutant_rejected",
           rc == 2 and parsed.get("code") in ("REQUIREMENT_COUNT", "REQUIREMENT_ID_GAP"),
           f"rc={rc} code={parsed.get('code')}")
    dc = _mkdtemp(); tr2, tb2, ff2, pf2 = _copy_authorities(dc)
    rc2, parsed2, _oj2, _ = _gen(dc, trace=tr2, table=tb2, first_fault=ff2, profile=pf2)
    _check("N5_control_passes", rc2 == 0 and parsed2.get("ok") is True,
           f"rc={rc2} code={parsed2.get('code')}")


def test_n6_duplicate_and_method_conflict() -> None:
    """N6a: inject a distinct SYS-082 (+matching table entry) -> REQUIREMENT_COUNT (!=81).
    N6b: a SYS with a conflicting verification_method across rows -> REQUIREMENT_METHOD_CONFLICT."""
    # N6a
    d = _mkdtemp(); tr, tb, ff, pf = _copy_authorities(d)
    trace = json.loads(tr.read_text())
    trace["items"].append({"requirement_id": "SYS-082", "authority_key": "module_contract_M99",
                           "implementation_owner": ["M99"], "verification_method": "formal",
                           "evidence_gate": "G3_RTL"})
    tr.write_text(json.dumps(trace))
    table = json.loads(tb.read_text())
    table["assignments"]["SYS-082"] = {"disposition": "in-scope-mapped", "e2e_scenarios": [],
                                       "evidence_owner": "formal", "testpoints": [],
                                       "work_package": "WP-SYS"}
    tb.write_text(json.dumps(table))
    rc, parsed, _oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    _check("N6a_82nd_req_rejected", rc == 2 and parsed.get("code") == "REQUIREMENT_COUNT",
           f"rc={rc} code={parsed.get('code')}")
    # N6b
    d2 = _mkdtemp(); tr2, tb2, ff2, pf2 = _copy_authorities(d2)
    trace2 = json.loads(tr2.read_text())
    trace2["items"].append({"requirement_id": "SYS-001", "authority_key": "module_contract_ALT",
                            "implementation_owner": ["M02"],
                            "verification_method": "CONFLICTING_METHOD",
                            "evidence_gate": "G3_RTL"})
    tr2.write_text(json.dumps(trace2))
    rc2, parsed2, _oj2, _ = _gen(d2, trace=tr2, table=tb2, first_fault=ff2, profile=pf2)
    _check("N6b_method_conflict_rejected",
           rc2 == 2 and parsed2.get("code") == "REQUIREMENT_METHOD_CONFLICT",
           f"rc={rc2} code={parsed2.get('code')}")


def test_n7_missing_evidence_owner() -> None:
    """N7: remove one SYS entry from the assignment table -> producer ASSIGNMENT_MISSING (rc=2)."""
    d = _mkdtemp(); tr, tb, ff, pf = _copy_authorities(d)
    table = json.loads(tb.read_text())
    table["assignments"].pop("SYS-001", None)
    tb.write_text(json.dumps(table))
    rc, parsed, _oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    _check("N7_assignment_missing_rejected",
           rc == 2 and parsed.get("code") == "ASSIGNMENT_MISSING",
           f"rc={rc} code={parsed.get('code')}")


def test_n8_unknown_work_package() -> None:
    """N8 (paired): change one assignment's work_package to WP-BOGUS -> UNKNOWN_WORK_PACKAGE;
    control: unmutated table -> rc=0."""
    d = _mkdtemp(); tr, tb, ff, pf = _copy_authorities(d)
    table = json.loads(tb.read_text())
    table["assignments"]["SYS-001"]["work_package"] = "WP-BOGUS"
    tb.write_text(json.dumps(table))
    rc, parsed, _oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    _check("N8_mutant_rejected",
           rc == 2 and parsed.get("code") == "UNKNOWN_WORK_PACKAGE",
           f"rc={rc} code={parsed.get('code')}")
    dc = _mkdtemp(); tr2, tb2, ff2, pf2 = _copy_authorities(dc)
    rc2, parsed2, _oj2, _ = _gen(dc, trace=tr2, table=tb2, first_fault=ff2, profile=pf2)
    _check("N8_control_passes", rc2 == 0 and parsed2.get("ok") is True,
           f"rc={rc2} code={parsed2.get('code')}")


def test_n9_13_of_14_first_fault() -> None:
    """N9 (paired): remove one producer_leg module (M18) from the first-fault yaml copy ->
    FIRST_FAULT_PRODUCER_MISMATCH; control: unmutated yaml -> rc=0."""
    import yaml
    d = _mkdtemp(); tr, tb, ff, pf = _copy_authorities(d)
    doc = yaml.safe_load(ff.read_text())
    doc["producer_legs"] = [p for p in doc["producer_legs"] if p.get("module") != "M18"]
    ff.write_text(yaml.safe_dump(doc))
    rc, parsed, _oj, _ = _gen(d, trace=tr, table=tb, first_fault=ff, profile=pf)
    _check("N9_mutant_rejected",
           rc == 2 and parsed.get("code") == "FIRST_FAULT_PRODUCER_MISMATCH",
           f"rc={rc} code={parsed.get('code')}")
    dc = _mkdtemp(); tr2, tb2, ff2, pf2 = _copy_authorities(dc)
    rc2, parsed2, _oj2, _ = _gen(dc, trace=tr2, table=tb2, first_fault=ff2, profile=pf2)
    _check("N9_control_passes", rc2 == 0 and parsed2.get("ok") is True,
           f"rc={rc2} code={parsed2.get('code')}")


def test_n10_coverage_threshold_changes_hash() -> None:
    """N10: a coverage-policy change is CAPTURED, not ignored — a seed from the real profile and a
    seed from a profile with coverage_targets.toggle=50 must have DIFFERENT content_hash."""
    d = _mkdtemp(); rc1, p1, _oj1, _ = _gen(d)
    d2 = _mkdtemp()
    prof = json.loads(PROFILE.read_text())
    prof["coverage_targets"]["toggle"] = 50
    pf = d2 / "profile_toggle50.json"; pf.write_text(json.dumps(prof))
    rc2, p2, _oj2, _ = _gen(d2, profile=pf)
    _check("N10_threshold_change_alters_hash",
           rc1 == 0 and rc2 == 0 and bool(p1.get("content_hash"))
           and p1.get("content_hash") != p2.get("content_hash"),
           f"h1={p1.get('content_hash', '')[:12]} h2={p2.get('content_hash', '')[:12]}")


def test_n11_mismatched_digest() -> None:
    """N11: mutate the recorded architecture_release digest in a valid seed (no content_hash
    recompute) -> compile_plan SEED_CONTENT_HASH_MISMATCH (a stale-binding rejection)."""
    d = _mkdtemp(); rc_g, _p, oj, _ = _gen(d)
    seed = json.loads(oj.read_text())
    seed["architecture_release"]["release_digest"] = "d-TAMPERED-DIGEST"
    tampered = d / "digest_tampered.json"; tampered.write_text(json.dumps(seed, indent=2))
    rc, verdict, plan = _compile(tampered)
    codes = ("SEED_CONTENT_HASH_MISMATCH", "SEED_AUTHORITY_STALE")
    _check("N11_mismatched_digest_rejected",
           rc_g == 0 and rc == 1 and verdict.get("valid") is False and plan is None
           and any(any(c in e for c in codes) for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)}")


def test_n12_silent_empty_fallback() -> None:
    """N12 (paired): a seed with EMPTY requirements[] and empty traceability -> REQ_SCHEMA_UNKNOWN
    conservation reject, NOT valid:true with 0 requirements; control: released seed -> valid:true
    with 81."""
    d = _mkdtemp()
    empty_seed = d / "empty_req_seed.json"
    empty_seed.write_text(json.dumps({"schema_version": "1.0.0", "requirements": []}))
    empty_tr = d / "empty_trace.json"; empty_tr.write_text(json.dumps({}))
    rc, verdict, plan = _compile(empty_seed, trace=empty_tr)
    _check("N12_mutant_rejected",
           rc == 1 and verdict.get("valid") is False and plan is None
           and any("REQ_SCHEMA_UNKNOWN" in e for e in verdict.get("errors", [])),
           f"rc={rc} errors={_errs(verdict)}")
    dc = _mkdtemp(); rc_g, _p, oj, _ = _gen(dc)
    rc2, verdict2, plan2 = _compile(oj)
    _check("N12_control_passes",
           rc_g == 0 and rc2 == 0 and verdict2.get("valid") is True
           and plan2 is not None and len(plan2.get("requirements", [])) == 81,
           f"rc={rc2} valid={verdict2.get('valid')} "
           f"reqs={len(plan2.get('requirements', [])) if plan2 else None}")


# ══════════════════════════════ runner ════════════════════════════════════════
def main() -> int:
    print("verification plan-seed producer + compile_plan consumer fixtures\n")
    try:
        test_p1_producer_schema_valid()
        test_p2_deterministic()
        test_p3_md_matches_json()
        test_p4_compile_plan_positive()
        test_p5_scenarios_and_ff_matrix()
        test_p6_emitter_pipeline_still_green()
        test_n1_missing_seed()
        test_n2_markdown_only_seed()
        test_n3_stale_run_local_seed()
        test_n4_canonical_items_need_seed()
        test_n5_80_of_81_requirements()
        test_n6_duplicate_and_method_conflict()
        test_n7_missing_evidence_owner()
        test_n8_unknown_work_package()
        test_n9_13_of_14_first_fault()
        test_n10_coverage_threshold_changes_hash()
        test_n11_mismatched_digest()
        test_n12_silent_empty_fallback()
    finally:
        for d in _tmpdirs:
            shutil.rmtree(d, ignore_errors=True)

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\nTOTAL: {passed}/{total} checks passed")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
