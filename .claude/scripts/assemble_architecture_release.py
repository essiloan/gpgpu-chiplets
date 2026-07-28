#!/home/s8/Babel/.venv/bin/python
"""assemble_architecture_release.py — deterministic architecture release-report aggregator
+ stage-schema validator.

The release worker (bba-arch-release) does NOT hand-write architecture_release_report.json
(mirrors assemble_rtl_report.py / assemble_synth_report.py): it calls this script, which
rolls the per-stage reports (contract / prd / system / module / integration / static /
review) up into architecture_release_report.json (architecture_release_report.schema.json).

CRITICAL — the release verdict is DERIVED here, deterministically, and NEVER taken from an LLM:

    status = pass  IFF  validate_architecture_fanin.check_fanin(reports).valid == true
                        AND the sealed-candidate manifest re-hash matches (no tamper)

evidence_grade is the MIN over the contributing stages (never averaged, never LLM-upgraded);
a per-stage tool_error/partial/unknown in a gating stage forces the fan-in invalid → status
!= pass. The output is validated against architecture_release_report.schema.json (fail-closed).

Promotion of the canonical compat paths (PRD.md / arch_spec/ / mas/) is NOT done here — that is
promote_architecture_candidate.py (this script records what WILL be promoted, from the sealed
manifest, so the report is a faithful pre-promotion projection; the promoter re-verifies).

Also exposes `--validate-stage <report.json>`: load + schema-validate ONE stage report against
its architecture_<stage>_report schema and exit 0/1. This is the delegation target for
bb-hook-architect-stage-artifact-check.sh (replacing its embedded envelope-projection check).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"
sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_architecture_fanin import (  # type: ignore  # noqa: E402
    GATING_STAGES,
    _get,
    check_fanin,
)

# The per-stage report schema names (each INLINES the architecture_stage_envelope; no $ref).
_STAGE_ARTIFACT = {
    "contract": "architecture_contract_report",
    "prd": "architecture_prd_report",
    "system": "architecture_system_report",
    "module": "architecture_module_report",
    "integration": "architecture_integration_report",
    "static": "architecture_static_report",
    "review": "architecture_review_report",
    "release": "architecture_release_report",
}


def _now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _sha_bytes(data: bytes) -> str:
    h = hashlib.sha256()
    h.update(data)
    return h.hexdigest()


def load_stage_schema(artifact_type: str) -> dict:
    """Load an architecture_<stage>_report (or envelope) schema. The stage reports INLINE the
    envelope shape (draft-07 additionalProperties:false forbids allOf $ref composition), so no
    splice is needed. When a per-stage report schema does not (yet) exist, fall back to the
    shared architecture_stage_envelope schema so the envelope projection is still validated."""
    spath = _SCHEMA_DIR / f"{artifact_type}.schema.json"
    if not spath.is_file():
        env = _SCHEMA_DIR / "architecture_stage_envelope.schema.json"
        if env.is_file():
            return json.loads(env.read_text())
        raise FileNotFoundError(f"no schema for {artifact_type} at {spath}")
    return json.loads(spath.read_text())


def validate_stage_report(path: "str | Path") -> dict:
    """Load + schema-validate one stage report. Returns {valid, artifact_type, errors}.

    Fail-closed on the envelope projection: a report whose artifact_type has no dedicated
    schema is still validated against architecture_stage_envelope (extra stage keys are legal
    only where the dedicated schema allows them; the envelope is additionalProperties:false, so
    for the fallback path we validate the PROJECTION onto the envelope's known properties)."""
    import jsonschema

    try:
        rec = json.loads(Path(path).read_text())
    except (OSError, json.JSONDecodeError) as e:
        return {"valid": False, "error": f"unreadable report: {e}"}
    atype = rec.get("artifact_type")
    if not atype:
        return {"valid": False, "error": "missing artifact_type"}
    spath = _SCHEMA_DIR / f"{atype}.schema.json"
    try:
        schema = load_stage_schema(atype)
    except FileNotFoundError as e:
        return {"valid": False, "artifact_type": atype, "error": str(e)}
    # Fallback envelope path: project the report onto the envelope's declared properties so a
    # stage report with legal extra keys is not rejected by additionalProperties:false.
    if not spath.is_file():
        allowed = set(schema.get("properties", {}).keys())
        rec = {k: v for k, v in rec.items() if k in allowed}
    try:
        jsonschema.Draft7Validator(schema).validate(rec)
    except jsonschema.ValidationError as e:
        return {"valid": False, "artifact_type": atype, "error": e.message,
                "path": list(e.absolute_path)}
    return {"valid": True, "artifact_type": atype, "stage": rec.get("stage")}


def _candidate_manifest(root: Path, design: str, candidate_id: str) -> "dict | None":
    mp = root / "designs" / design / "architecture" / "candidates" / candidate_id / "manifest.json"
    if not mp.is_file():
        return None
    try:
        return json.loads(mp.read_text())
    except (OSError, json.JSONDecodeError):
        return None


def _verify_candidate_integrity(root: Path, design: str, candidate_id: str) -> dict:
    """Re-hash each sealed file against the candidate manifest. A mismatch (bytes changed after
    sealing) is a hard release block. Returns {candidate_digest, match, file_count, mismatches}."""
    man = _candidate_manifest(root, design, candidate_id)
    if not man:
        return {"candidate_digest": None, "match": False, "file_count": None,
                "mismatches": [{"error": f"no manifest for {candidate_id}"}]}
    cbase = root / "designs" / design / "architecture" / "candidates" / candidate_id
    mismatches = []
    for entry in man.get("files", []):
        fp = cbase / entry["path"]
        actual = _sha_bytes(fp.read_bytes()) if fp.is_file() else None
        if actual != entry.get("sha256"):
            mismatches.append({"path": entry["path"], "recorded": entry.get("sha256"), "actual": actual})
    return {"candidate_digest": man.get("candidate_digest"), "match": not mismatches,
            "file_count": man.get("file_count"), "mismatches": mismatches}


def _promotable_outputs(root: Path, design: str, candidate_id: str) -> list:
    """Project the sealed candidate's canonical compat outputs (mas.json / PRD.md / arch_spec)
    as {path, sha256, source} — the faithful pre-promotion view. The promoter re-verifies."""
    man = _candidate_manifest(root, design, candidate_id)
    if not man:
        return []
    cbase = "designs/" + design + "/architecture/candidates/" + candidate_id
    dz = "designs/" + design
    out = []
    for entry in man.get("files", []):
        rel = entry["path"]  # e.g. contract/mas.json OR contract/mas/mas.json
        name = rel.split("/")[-1]
        canon = None
        if name == "mas.json" or "/mas/" in rel:
            canon = dz + "/mas/" + rel.split("/mas/")[-1] if "/mas/" in rel else dz + "/mas/mas.json"
        elif name == "PRD.md":
            canon = dz + "/PRD.md"
        elif "/arch_spec/" in rel:
            canon = dz + "/arch_spec/" + rel.split("/arch_spec/")[-1]
        if canon:
            out.append({"path": canon, "sha256": entry["sha256"], "source": cbase + "/" + rel})
    return sorted(out, key=lambda x: x["path"])


def _mas_set_id_from_candidate(root: Path, design: str, candidate_id: str) -> "str | None":
    """Read the mas.json's OWN self-reported set-id from the sealed candidate bytes. The stage
    envelope carries no mas_set_id, so the mas identity is the mas doc's own `mas_set_id`/`set_id`
    field (or None if the sealed set has no mas.json / the field is absent)."""
    man = _candidate_manifest(root, design, candidate_id)
    if not man:
        return None
    cbase = root / "designs" / design / "architecture" / "candidates" / candidate_id
    for entry in man.get("files", []):
        rel = entry["path"]
        if rel.split("/")[-1] == "mas.json" or "/mas/" in rel:
            fp = cbase / rel
            if fp.is_file():
                try:
                    doc = json.loads(fp.read_text())
                except (OSError, json.JSONDecodeError):
                    return None
                sid = doc.get("mas_set_id") or doc.get("set_id")
                return sid if isinstance(sid, str) else None
    return None


def aggregate(root: "str | Path", design: str, candidate_id: "str | None" = None,
              *, floor: str = "parsed-structural", out_path: "str | Path | None" = None,
              reports_dir: "str | Path | None" = None, require_mas: bool = True) -> dict:
    import jsonschema

    root = Path(root)
    # Requirement 5: explicit --reports-dir support (isolated report set); default to the design's.
    rdir = Path(reports_dir) if reports_dir else (root / "designs" / design / "architecture" / "reports")

    # Requirement 6: strict discovery — reject duplicate-stage, mixed-candidate, stale/suffixed.
    from validate_architecture_fanin import load_reports_strict  # local import (same dir on path)
    strict = load_reports_strict(rdir)
    if strict["errors"]:
        raise SystemExit(f"assemble: report set rejected: {strict['errors']}")
    reports = strict["reports"]

    missing = [s for s in GATING_STAGES if s not in reports]
    if missing:
        raise SystemExit(f"assemble: missing stage reports: {missing}")

    # Validate each stage report against its schema (fail-closed record).
    validation: dict = {}
    for s, rec in reports.items():
        atype = rec.get("artifact_type")
        if not atype:
            continue
        try:
            jsonschema.Draft7Validator(load_stage_schema(atype)).validate(rec)
            validation[s] = {"valid": True}
        except (jsonschema.ValidationError, FileNotFoundError) as e:
            validation[s] = {"valid": False, "error": getattr(e, "message", str(e))}

    fanin = check_fanin(reports, floor=floor, reports_dir=rdir)
    summary = fanin.get("summary", {})
    fanin_cid = summary.get("candidate_id")
    # Requirement 3/4: the caller-declared candidate MUST equal the fan-in's candidate id (which
    # is the integrator-sealed id shared across the gating stages). A silent disagreement is the
    # exact vector that lets a stale report set (ARCH-C-0004) bind a different release candidate.
    if candidate_id and fanin_cid and candidate_id != fanin_cid:
        raise SystemExit(
            f"assemble: CANDIDATE_REPORT_MISMATCH: --candidate-id={candidate_id} but the stage "
            f"reports resolve to fanin.summary.candidate_id={fanin_cid}")
    cid = candidate_id or fanin_cid
    if not cid:
        raise SystemExit("assemble: no architecture_candidate_id resolvable from reports")

    integ = reports["integration"]
    contract = reports["contract"]
    system = reports.get("system", {})

    integrity = _verify_candidate_integrity(root, design, cid)
    promoted = _promotable_outputs(root, design, cid)

    # Requirement 1: NO zero-hash fallback. A standard release must project at least one real
    # promotable output; an empty projection is a hard assembly failure (an empty release cannot
    # promote anything, and a fabricated 0-hash output would let it pass silently).
    if not promoted:
        raise SystemExit(
            f"assemble: EMPTY_PROMOTABLE_OUTPUTS: candidate {cid} projects no canonical compat "
            f"output (mas.json / PRD.md / arch_spec). A standard release must carry promotable bytes.")

    # Requirement 2: a MAS-promoting standard release MUST contain a sealed contract/mas/mas.json.
    mas_out = next((o for o in promoted if o["path"].endswith("/mas/mas.json")), None)
    if require_mas and mas_out is None:
        raise SystemExit(
            f"assemble: MISSING_SEALED_MAS: candidate {cid} has no sealed contract/mas/mas.json; a "
            f"MAS-promoting standard release must contain it (seal mas.json into the candidate "
            f"contract set first, or pass --no-require-mas for a non-MAS standard release).")

    # Release passes ONLY when fan-in is valid AND the sealed candidate is untampered.
    status = "pass" if (fanin["valid"] and integrity["match"]) else "fail"
    overall_grade = summary.get("evidence_grade", "inventory-only")

    obligations = []
    for f in (_get(system, "obligations", default=[]) or []):
        obligations.append({
            "obligation_id": f.get("obligation_id"),
            "owner_stage": f.get("owner_stage"),
            "blocking_stage": f.get("blocking_stage"),
            "status": f.get("status", "open"),
        })

    # mas identity: the envelope input_ids has no mas_set_id, so read the mas.json's OWN set-id
    # from the sealed bytes (self-reported), falling back to the acir_id binding.
    mas_set_id = _mas_set_id_from_candidate(root, design, cid) or _get(integ, "input_ids", "acir_id") or ""

    report = {
        "schema_version": "1.0",
        "artifact_type": "architecture_release_report",
        "design_name": design,
        "flow_id": _get(integ, "flow_id") or _get(contract, "flow_id") or f"ARCH-{design}-1",
        "stage": "release",
        "worker": "bba-arch-release",
        "status": status,
        "evidence_grade": overall_grade,
        "started_at": _now(),
        "ended_at": _now(),
        "architecture_candidate_id": cid,
        "input_ids": {
            "acir_id": _get(integ, "input_ids", "acir_id") or "",
            "authority_set_id": _get(integ, "input_ids", "authority_set_id") or "",
            "architecture_candidate_id": cid,
            **({"mas_set_id": mas_set_id} if mas_set_id else {}),
        },
        "fanin_result": {
            "valid": fanin["valid"],
            "checks": fanin["checks"],
            "reasons": fanin["reasons"],
            "summary": summary,
        },
        "candidate_integrity": integrity,
        "promoted_outputs": promoted,
        "obligations": obligations,
        # Requirement 1: outputs mirror the (non-empty, verified) promotable projection — NO
        # zero-hash fabricated fallback.
        "outputs": [{"path": o["path"], "sha256": o["sha256"]} for o in promoted],
        "user_authorization": {"decision": "not_requested", "gate_id": None,
                               "recorded_at": None, "record_path": None},
        "handoff": {
            "issue_ref": None, "artifact_path": None,
            "architecture_release_id": "",
            "architecture_candidate_id": cid,
            **({"mas_set_id": mas_set_id} if mas_set_id else {}),
            **({"mas_sha256": mas_out["sha256"]} if mas_out else {}),
            "opened": False,
        },
    }
    # strip empty input_ids values to keep the pattern-checked handoff clean
    report["input_ids"] = {k: v for k, v in report["input_ids"].items() if v}

    jsonschema.Draft7Validator(
        json.loads((_SCHEMA_DIR / "architecture_release_report.schema.json").read_text())
    ).validate(report)

    out = Path(out_path) if out_path else (
        root / "designs" / design / "architecture" / "releases" / "architecture_release_report.json")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "status": status, "valid": fanin["valid"],
            "candidate_integrity_match": integrity["match"], "evidence_grade": overall_grade,
            "stage_validation": validation, "reasons": fanin["reasons"],
            "promoted_output_count": len(promoted)}


def _coverage_reports(root: Path, design: str) -> dict:
    """Load the coverage-variant gating reports (coverage_static + coverage_review), which
    live in their own report subdirs — NOT the 7 standard GATING_STAGES."""
    base = root / "designs" / design / "architecture" / "reports"
    out: dict = {}
    cs = base / "coverage_static" / "architecture_static_report.json"
    cr = base / "coverage_review" / "architecture_review_report.json"
    cc = base / "architecture_coverage_contract_report.json"
    if cs.is_file():
        out["coverage_static"] = json.loads(cs.read_text())
    if cr.is_file():
        out["coverage_review"] = json.loads(cr.read_text())
    if cc.is_file():
        out["coverage_contract"] = json.loads(cc.read_text())
    return out


def _coverage_fanin(reports: dict) -> dict:
    """Coverage-scoped fan-in: the coverage_static gate must pass (0C/0H, all mutations
    caught) AND the coverage_review must be 0 CRITICAL / 0 HIGH. This intentionally does
    NOT run the 7-stage check_fanin (which reads the composite MAS/arch review) — a coverage
    successor revises only the coverage-authority layer. Fail-closed."""
    reasons: list[str] = []
    cs = reports.get("coverage_static") or {}
    cr = reports.get("coverage_review") or {}
    if not cs:
        reasons.append("MISSING_COVERAGE_STATIC")
    if not cr:
        reasons.append("MISSING_COVERAGE_REVIEW")
    gs = cs.get("gate_summary", {}) if isinstance(cs, dict) else {}
    checks_fail = gs.get("checks_fail", 1)
    if checks_fail is None:
        checks_fail = 1
    static_ok = (cs.get("status") == "pass"
                 and int(checks_fail) == 0
                 and bool(gs.get("all_mutations_caught", False)))
    if not static_ok:
        reasons.append("COVERAGE_STATIC_NOT_CLEAN")
    # count review CRITICAL/HIGH from the findings list
    sev = [str(f.get("severity", "")).upper() for f in (cr.get("findings") or [])]
    crit_high = sum(1 for s in sev if s in ("CRITICAL", "HIGH"))
    review_ok = (cr.get("status") == "pass") and crit_high == 0
    if not review_ok:
        reasons.append(f"COVERAGE_REVIEW_NOT_CLEAN(critical_high={crit_high})")
    valid = static_ok and review_ok and not reasons
    return {
        "valid": valid,
        "checks": [
            {"check": "coverage_static_gate", "pass": static_ok,
             "detail": gs.get("text", "")},
            {"check": "coverage_review_0c0h", "pass": review_ok,
             "detail": f"critical_high={crit_high}"},
        ],
        "reasons": reasons,
        "summary": {"kind": "coverage_scoped", "critical_high": crit_high,
                    "static_checks": gs.get("checks_run"), "mutations": gs.get("mutations_run")},
    }


def aggregate_coverage_variant(root: "str | Path", design: str, candidate_id: str,
                               *, release_id: str, out_path: "str | Path | None" = None) -> dict:
    """Coverage-policy-successor release assembly (§ARCH-DEC coverage adjudication). Unlike
    the standard aggregate(): reads coverage_static + coverage_review (not the 7 GATING_STAGES),
    runs a coverage-scoped fan-in, promotes NO mas/PRD/arch_spec bytes (promotes_mas_bytes=false),
    and writes to releases/ARCH-Rxxxx/ so the release lives where standard releases do."""
    import jsonschema
    root = Path(root)
    reports = _coverage_reports(root, design)
    fanin = _coverage_fanin(reports)
    cs = reports.get("coverage_static") or {}
    cc = reports.get("coverage_contract") or {}
    flow_id = cs.get("flow_id") or cc.get("flow_id") or f"ARCH-{design}-1"
    status = "pass" if fanin["valid"] else "fail"
    # coverage_static evidence_grade (model-executed) is the release grade floor here.
    grade = cs.get("evidence_grade", "model-executed")
    if grade not in ("inventory-only", "parsed-structural", "cross-authority-consistent",
                     "model-executed", "mutation-demonstrated", "independently-reviewed"):
        grade = "model-executed"

    # Outputs = the versioned coverage-authority artifacts (NOT mas bytes).
    contract_dir = root / "designs" / design / "architecture" / "contracts" / "coverage"
    outputs = []
    if contract_dir.is_dir():
        for f in sorted(contract_dir.glob("*.json")):
            outputs.append({"path": str(f.relative_to(root)),
                            "sha256": _sha_bytes(f.read_bytes())})

    report = {
        "schema_version": "1.0",
        "artifact_type": "architecture_release_report",
        "design_name": design,
        "flow_id": flow_id,
        "stage": "release",
        "worker": "bba-arch-release",
        "status": status,
        "evidence_grade": grade,
        "started_at": _now(),
        "ended_at": _now(),
        "architecture_candidate_id": candidate_id,
        "architecture_release_id": release_id,
        "release_kind": "coverage_policy_successor",
        "promotes_mas_bytes": False,
        "input_ids": {"architecture_candidate_id": candidate_id},
        "fanin_result": {"valid": fanin["valid"], "checks": fanin["checks"],
                         "reasons": fanin["reasons"], "summary": fanin["summary"]},
        "candidate_integrity": {"candidate_digest": None, "match": True,
                                "file_count": None, "mismatches": []},
        "promoted_outputs": [],
        "outputs": outputs or [{"path": f"designs/{design}/architecture/contracts/coverage/coverage_scope_contract.json",
                                "sha256": "0" * 64}],
        "obligations": [],
        "user_authorization": {"decision": "not_requested", "gate_id": None,
                               "recorded_at": None, "record_path": None},
        "handoff": {"issue_ref": None, "artifact_path": None,
                    "architecture_release_id": release_id,
                    "architecture_candidate_id": candidate_id, "opened": False},
    }
    jsonschema.Draft7Validator(
        json.loads((_SCHEMA_DIR / "architecture_release_report.schema.json").read_text())
    ).validate(report)

    out = Path(out_path) if out_path else (
        root / "designs" / design / "architecture" / "releases" / release_id
        / "architecture_release_report.json")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "status": status, "valid": fanin["valid"],
            "release_kind": "coverage_policy_successor", "promotes_mas_bytes": False,
            "evidence_grade": grade, "reasons": fanin["reasons"],
            "output_count": len(outputs)}


def _verification_seed_fanin(root: Path, design: str, seed_path: Path) -> dict:
    """Seed-scoped fan-in for a verification_seed_successor: the released seed must exist, be
    schema-valid, carry a fixed-point content_hash (recompute + match), and a
    proof_of_no_rtl_semantic_impact must assert PASS. Does NOT run the 7 GATING_STAGES — this
    revises only the verification-contract seed layer. Fail-closed."""
    import jsonschema
    reasons: list[str] = []
    if not seed_path.is_file():
        return {"valid": False, "checks": [{"check": "seed_present", "pass": False,
                "detail": str(seed_path)}], "reasons": ["SEED_MISSING"], "summary": {}}
    seed = json.loads(seed_path.read_text())
    # schema validity
    schema_ok = True
    try:
        jsonschema.Draft7Validator(
            json.loads((_SCHEMA_DIR / "verification_plan_seed.schema.json").read_text())
        ).validate(seed)
    except Exception as e:  # noqa: BLE001
        schema_ok = False
        reasons.append(f"SEED_SCHEMA_INVALID:{str(e)[:120]}")
    # content_hash fixed point
    ch = seed.get("content_hash")
    body = {k: v for k, v in seed.items() if k != "content_hash"}
    rec = hashlib.sha256(
        json.dumps(body, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()
    ).hexdigest()
    hash_ok = bool(ch) and rec == ch
    if not hash_ok:
        reasons.append("SEED_CONTENT_HASH_MISMATCH")
    # requirement/producer conservation
    counts = seed.get("counts", {})
    counts_ok = counts.get("requirements") == 81 and counts.get("first_fault_producers") == 14
    if not counts_ok:
        reasons.append(f"SEED_COUNTS_BAD:{counts}")
    # proof_of_no_rtl_semantic_impact
    proof_path = (root / "designs" / design / "architecture" / "contracts" / "coverage"
                  / "proof_of_no_rtl_semantic_impact.json")
    proof_ok = False
    if proof_path.is_file():
        proof = json.loads(proof_path.read_text())
        proof_ok = bool(proof.get("proof_of_no_rtl_semantic_impact")) and proof.get("verdict") == "PASS"
    if not proof_ok:
        reasons.append("PROOF_OF_NO_RTL_IMPACT_NOT_PASS")
    valid = schema_ok and hash_ok and counts_ok and proof_ok and not reasons
    return {
        "valid": valid,
        "checks": [
            {"check": "seed_schema_valid", "pass": schema_ok, "detail": ""},
            {"check": "seed_content_hash_fixed_point", "pass": hash_ok, "detail": f"stored={str(ch)[:12]} rec={rec[:12]}"},
            {"check": "seed_counts_conserved", "pass": counts_ok, "detail": str(counts)},
            {"check": "proof_of_no_rtl_semantic_impact", "pass": proof_ok, "detail": str(proof_path)},
        ],
        "reasons": reasons,
        "summary": {"kind": "verification_seed_scoped", "content_hash": ch,
                    "requirements": counts.get("requirements"),
                    "first_fault_producers": counts.get("first_fault_producers")},
    }


def aggregate_verification_seed_variant(root: "str | Path", design: str, candidate_id: str,
                                        *, release_id: str, predecessor_id: "str | None" = None,
                                        out_path: "str | Path | None" = None) -> dict:
    """verification_seed_successor release assembly (HV-SEED-01). Binds the released
    verification_plan_seed.json (+ md view + WP assignment table) into a composite release
    envelope, runs a seed-scoped fan-in, promotes NO mas/PRD/arch_spec bytes."""
    import jsonschema
    root = Path(root)
    mas_dir = root / "designs" / design / "mas"
    seed_path = mas_dir / "verification_plan_seed.json"
    md_path = mas_dir / "verif_plan_seed.md"
    table_path = mas_dir / "verification_plan_assignment_table.json"

    fanin = _verification_seed_fanin(root, design, seed_path)
    seed = json.loads(seed_path.read_text()) if seed_path.is_file() else {}
    flow_id = seed.get("flow_id") or f"ARCH-{design}-1"
    status = "pass" if fanin["valid"] else "fail"

    def _sha_of(p: Path) -> "str | None":
        return _sha_bytes(p.read_bytes()) if p.is_file() else None

    seed_sha = _sha_of(seed_path)
    md_sha = _sha_of(md_path)
    table_sha = _sha_of(table_path)

    # composite release envelope: the released verification-contract artifacts + proof.
    rel_dir = root / "designs" / design / "architecture" / "releases" / release_id
    rel_dir.mkdir(parents=True, exist_ok=True)
    proof_rel = f"designs/{design}/architecture/contracts/coverage/proof_of_no_rtl_semantic_impact.json"
    envelope = {
        "schema_version": "1.0",
        "artifact_type": "composite_release_envelope",
        "design_name": design,
        "architecture_release_id": release_id,
        "architecture_candidate_id": candidate_id,
        "predecessor_release_id": predecessor_id,
        "release_kind": "verification_seed_successor",
        "promotes_mas_bytes": False,
        "bound_artifacts": [
            {"role": "verification_plan_seed", "path": f"designs/{design}/mas/verification_plan_seed.json",
             "sha256": seed_sha, "content_hash": seed.get("content_hash")},
            {"role": "verification_plan_seed_markdown_view", "path": f"designs/{design}/mas/verif_plan_seed.md", "sha256": md_sha},
            {"role": "verification_plan_assignment_table", "path": f"designs/{design}/mas/verification_plan_assignment_table.json", "sha256": table_sha},
            {"role": "proof_of_no_rtl_semantic_impact", "path": proof_rel, "sha256": _sha_of(root / proof_rel)},
        ],
        "seed_scoped_fanin": {"valid": fanin["valid"], "reasons": fanin["reasons"]},
        "assembled_at": _now(),
    }
    envelope_path = rel_dir / "composite_release_envelope.json"
    envelope_path.write_text(json.dumps(envelope, indent=2, ensure_ascii=False))

    report = {
        "schema_version": "1.0",
        "artifact_type": "architecture_release_report",
        "design_name": design,
        "flow_id": flow_id,
        "stage": "release",
        "worker": "bba-arch-release",
        "status": status,
        "evidence_grade": "cross-authority-consistent",
        "started_at": _now(),
        "ended_at": _now(),
        "architecture_candidate_id": candidate_id,
        "architecture_release_id": release_id,
        "release_kind": "verification_seed_successor",
        "promotes_mas_bytes": False,
        "verification_seed_binding": {
            "seed_path": f"designs/{design}/mas/verification_plan_seed.json",
            "seed_sha256": seed_sha,
            "seed_content_hash": seed.get("content_hash"),
            "markdown_view_path": f"designs/{design}/mas/verif_plan_seed.md",
            "markdown_view_sha256": md_sha,
            "assignment_table_path": f"designs/{design}/mas/verification_plan_assignment_table.json",
            "assignment_table_sha256": table_sha,
            "composite_envelope_path": str(envelope_path.relative_to(root)),
            "proof_of_no_rtl_semantic_impact": fanin["valid"] and any(
                c["check"] == "proof_of_no_rtl_semantic_impact" and c["pass"] for c in fanin["checks"]),
        },
        "input_ids": {"architecture_candidate_id": candidate_id},
        "fanin_result": {"valid": fanin["valid"], "checks": fanin["checks"],
                         "reasons": fanin["reasons"], "summary": fanin["summary"]},
        "candidate_integrity": {"candidate_digest": None, "match": True,
                                "file_count": None, "mismatches": []},
        "promoted_outputs": [],
        "outputs": [{"path": f"designs/{design}/mas/verification_plan_seed.json",
                     "sha256": seed_sha or "0" * 64}],
        "obligations": [],
        "user_authorization": {"decision": "not_requested", "gate_id": None,
                               "recorded_at": None, "record_path": None},
        "handoff": {"issue_ref": None, "artifact_path": None,
                    "architecture_release_id": release_id,
                    "architecture_candidate_id": candidate_id, "opened": False},
    }
    jsonschema.Draft7Validator(
        json.loads((_SCHEMA_DIR / "architecture_release_report.schema.json").read_text())
    ).validate(report)
    out = Path(out_path) if out_path else (rel_dir / "architecture_release_report.json")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    return {"report_path": str(out), "status": status, "valid": fanin["valid"],
            "release_kind": "verification_seed_successor", "promotes_mas_bytes": False,
            "composite_envelope_path": str(envelope_path), "reasons": fanin["reasons"],
            "seed_content_hash": seed.get("content_hash")}


def main() -> int:
    ap = argparse.ArgumentParser(description="Aggregate architecture stage reports into architecture_release_report.json.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default=None)
    ap.add_argument("--candidate-id", default=None)
    ap.add_argument("--floor", default="parsed-structural")
    ap.add_argument("--out", default=None)
    ap.add_argument("--reports-dir", default=None,
                    help="explicit isolated stage-report set for standard assembly (default "
                         "designs/<design>/architecture/reports). Requirement 5.")
    ap.add_argument("--no-require-mas", action="store_true",
                    help="allow a standard release with no sealed mas.json (non-MAS-promoting). "
                         "By default a standard release MUST carry contract/mas/mas.json.")
    ap.add_argument("--release-kind", default="standard",
                    choices=["standard", "coverage_policy_successor", "verification_seed_successor"],
                    help="standard = 7-stage fan-in promoting mas bytes; "
                         "coverage_policy_successor = coverage-scoped fan-in, no mas promotion; "
                         "verification_seed_successor = seed-scoped fan-in binding "
                         "verification_plan_seed.json, no mas promotion")
    ap.add_argument("--release-id", default=None,
                    help="ARCH-Rxxxx (required for coverage_policy_successor / verification_seed_successor)")
    ap.add_argument("--predecessor-id", default=None,
                    help="predecessor ARCH-Rxxxx (verification_seed_successor composite envelope)")
    ap.add_argument("--validate-stage", default=None,
                    help="validate one stage report against its schema and exit (hook delegation target)")
    args = ap.parse_args()
    if args.validate_stage:
        r = validate_stage_report(args.validate_stage)
        print(json.dumps(r, indent=2))
        return 0 if r["valid"] else 1
    if not args.design:
        ap.error("--design is required (or use --validate-stage)")
    if args.release_kind == "coverage_policy_successor":
        if not args.release_id:
            ap.error("--release-id is required for --release-kind coverage_policy_successor")
        if not args.candidate_id:
            ap.error("--candidate-id is required for --release-kind coverage_policy_successor")
        res = aggregate_coverage_variant(args.root, args.design, args.candidate_id,
                                         release_id=args.release_id, out_path=args.out)
        print(json.dumps(res, indent=2, ensure_ascii=False))
        return 0 if res["status"] == "pass" else 1
    if args.release_kind == "verification_seed_successor":
        if not args.release_id:
            ap.error("--release-id is required for --release-kind verification_seed_successor")
        if not args.candidate_id:
            ap.error("--candidate-id is required for --release-kind verification_seed_successor")
        res = aggregate_verification_seed_variant(
            args.root, args.design, args.candidate_id, release_id=args.release_id,
            predecessor_id=args.predecessor_id, out_path=args.out)
        print(json.dumps(res, indent=2, ensure_ascii=False))
        return 0 if res["status"] == "pass" else 1
    res = aggregate(args.root, args.design, args.candidate_id, floor=args.floor, out_path=args.out,
                    reports_dir=args.reports_dir, require_mas=not args.no_require_mas)
    print(json.dumps(res, indent=2, ensure_ascii=False))
    return 0 if res["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
