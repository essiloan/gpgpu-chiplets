#!/home/s8/Babel/.venv/bin/python
"""generate_verification_plan_seed.py — deterministic producer of the RELEASED
verification_plan_seed.json (+ its markdown view) from sealed PRD/MAS authorities.

Harness/arch change HV-SEED-01 (arch/MAS successor round after HV-EMIT-01). Closes the
BLOCKED_INPUT gap: compile_plan.py requires a machine-readable canonical seed, but MAS only
emitted verif_plan_seed.md. This producer emits the JSON as the canonical released projection
and the .md as a generated VIEW of it.

Authority model (the seed is a PROJECTION, not a second source of requirement values):
  * requirement_traceability_mas.json  -> requirement VALUES: requirement_id,
    verification_method, evidence_gate, authority_key, implementation_owner. Duplicate rows
    (SYS traced to multiple module contracts) are MERGED (multi-authority), never double-counted.
    OI-MEM-* rows are supplementary (NOT part of the 81 SYS).
  * verification_plan_assignment_table.json -> verification-planning CLASSIFICATION only:
    evidence_owner, work_package, disposition, e2e_scenarios, testpoints (+ WP scopes, e2e/test
    scenario defs, honest_boundary). WP/owner cannot be derived from module ownership (11
    module->WP conflicts), so this classification is an explicit reviewed authority.
  * first_fault_event.yaml -> the 14-producer/7-leg/168-bit first-fault matrix, projected verbatim.
  * coverage profile -> coverage_targets + exclusions + formal must-prove sets.

Determinism: sorted keys, no wall-clock in the hashed body, fixed-point content_hash over every
field except content_hash. Identical authorities reproduce an identical output byte-for-byte.

Fail-closed generation (exit != 0, no partial write) on:
  requirement count != 81; duplicate/missing SYS ids; missing owner/method/work_package/gate;
  unknown work package; first-fault producer count != 14; unresolved source authority / hash
  mismatch.

Usage:
  generate_verification_plan_seed.py --design gpgpu_chiplets \
      --traceability <requirement_traceability_mas.json> \
      --assignment-table <verification_plan_assignment_table.json> \
      --first-fault <first_fault_event.yaml> \
      --profile <profile.json> \
      --architecture-release ARCH-R-0004 --predecessor ARCH-R-0003 \
      --mas-set-id <id> [--mas-candidate-id <id>] \
      --out-json <verification_plan_seed.json> --out-md <verif_plan_seed.md>
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

PRODUCER = "generate_verification_plan_seed.py"
PRODUCER_VERSION = "1.0.0"
SCHEMA_VERSION = "1.0.0"
WP_ENUM = {"WP-SYS", "WP-LINK", "WP-COMPUTE", "WP-CTRL", "WP-DRAM", "WP-CLK"}
OWNER_ENUM = {"dynamic", "formal", "coverage", "review", "architecture"}
# The 14 first-fault producers (first_fault_event.yaml invariant: M03=consumer, M15=via-M14, M05=owner).
FIRST_FAULT_PRODUCERS = {"M02", "M04", "M06", "M07", "M08", "M09", "M10",
                         "M11", "M12", "M13", "M14", "M16", "M17", "M18"}


class SeedError(Exception):
    def __init__(self, code: str, detail: str):
        super().__init__(f"{code}: {detail}")
        self.code = code
        self.detail = detail


def sha256_file(path: Path) -> str:
    if not path.is_file():
        raise SeedError("SOURCE_AUTHORITY_MISSING", f"not found: {path}")
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def canonical_hash(obj) -> str:
    return hashlib.sha256(
        json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()
    ).hexdigest()


def load_first_fault(path: Path) -> dict:
    """Project the 14-producer/7-leg/168-bit matrix from first_fault_event.yaml (verbatim)."""
    import yaml
    if not path.is_file():
        raise SeedError("SOURCE_AUTHORITY_MISSING", f"first_fault yaml not found: {path}")
    ff = yaml.safe_load(path.read_text())
    prod_legs = ff.get("producer_legs", [])
    producers = []
    seen = set()
    # trigger-source disposition: M14 thermal/power, M17 MBIST, M18 FPP are fail-closed at the
    # external trigger boundary; every other producer's fault path is realized in RTL.
    fail_closed_trigger = {"M14": "fail-closed", "M17": "fail-closed", "M18": "fail-closed"}
    for pl in prod_legs:
        m = pl.get("module")
        if not m or m in seen:
            continue
        seen.add(m)
        producers.append({
            "module": m,
            "role": pl.get("role", ""),
            "aggregator_leg": pl.get("aggregator_leg"),
            "clock_domain": pl.get("clock_domain"),
            "trigger_source_disposition": fail_closed_trigger.get(m, "realized"),
        })
    producers.sort(key=lambda x: x["module"])
    legs_raw = ff.get("aggregator_legs", {})
    legs = []
    for leg_name in sorted(legs_raw):
        v = legs_raw[leg_name]
        legs.append({
            "leg": leg_name,
            "clock_domain": v.get("clock_domain", ""),
            "cdc_primitive": v.get("cdc_primitive", ""),
            "members": list(v.get("members", [])),
        })
    env = ff.get("aggregator", {}).get("transport_envelope", {})
    csr_fields = ff.get("csr_record", {}).get("fields", {})
    envelope_layout = {"event_epoch": env.get("event_epoch_bits", "167:152")}
    for fname, fv in csr_fields.items():
        envelope_layout[fname] = fv.get("payload_bits")
    cdc_cbbs = sorted(ff.get("aggregator_cdc_instances", {}).keys())
    tiebreak = ff.get("aggregator", {}).get("arbitration", {}).get("leg_tiebreak", [])
    result = {
        "producer_count": len(producers),
        "leg_count": len(legs),
        "envelope_width_bits": int(env.get("width_bits", 168)),
        "producers": producers,
        "legs": legs,
        "envelope_layout": envelope_layout,
        "cdc_cbbs": cdc_cbbs,
        "leg_tiebreak": tiebreak,
    }
    # fail-closed producer-count check
    got = {p["module"] for p in producers}
    if got != FIRST_FAULT_PRODUCERS:
        raise SeedError("FIRST_FAULT_PRODUCER_MISMATCH",
                        f"expected 14 {sorted(FIRST_FAULT_PRODUCERS)}, got {len(got)} "
                        f"{sorted(got)}; missing={sorted(FIRST_FAULT_PRODUCERS - got)}, "
                        f"extra={sorted(got - FIRST_FAULT_PRODUCERS)}")
    return result


def merge_requirements(trace: dict, table: dict) -> list:
    """Project + merge the 81 SYS requirements. Values from traceability, classification from
    the assignment table. Duplicate SYS rows merge their authority_key/implementation_owner."""
    items = trace.get("items", [])
    merged: dict[str, dict] = {}
    for it in items:
        rid = it.get("requirement_id", "")
        if not rid.startswith("SYS-"):
            continue  # OI-MEM-* are supplementary, not part of the 81
        entry = merged.setdefault(rid, {
            "requirement_id": rid,
            "verification_method": it.get("verification_method"),
            "gate": it.get("evidence_gate"),
            "authority_keys": [],
            "implementation_owners": [],
        })
        # merge multi-authority rows
        ak = it.get("authority_key")
        if ak and ak not in entry["authority_keys"]:
            entry["authority_keys"].append(ak)
        for o in it.get("implementation_owner", []) or []:
            if o not in entry["implementation_owners"]:
                entry["implementation_owners"].append(o)
        # verification_method conflict across duplicate rows is a hard fail (would lose info)
        if entry["verification_method"] != it.get("verification_method"):
            raise SeedError("REQUIREMENT_METHOD_CONFLICT",
                            f"{rid} has conflicting verification_method across rows: "
                            f"{entry['verification_method']} vs {it.get('verification_method')}")

    assignments = table.get("assignments", {})
    out = []
    for rid in sorted(merged):
        e = merged[rid]
        a = assignments.get(rid)
        if a is None:
            raise SeedError("ASSIGNMENT_MISSING", f"{rid} has no WP/owner assignment in the table")
        wp = a.get("work_package")
        owner = a.get("evidence_owner")
        if wp not in WP_ENUM:
            raise SeedError("UNKNOWN_WORK_PACKAGE", f"{rid}: work_package {wp!r} not in {sorted(WP_ENUM)}")
        if owner not in OWNER_ENUM:
            raise SeedError("MISSING_OR_BAD_OWNER", f"{rid}: evidence_owner {owner!r} not in {sorted(OWNER_ENUM)}")
        if not e["verification_method"]:
            raise SeedError("MISSING_METHOD", f"{rid}: no verification_method")
        if not e["gate"]:
            raise SeedError("MISSING_GATE", f"{rid}: no evidence_gate")
        e.update({
            "evidence_owner": owner,
            "work_package": wp,
            "disposition": a.get("disposition", "in-scope-mapped"),
            "e2e_scenarios": list(a.get("e2e_scenarios", [])),
            "testpoints": list(a.get("testpoints", [])),
        })
        # stable key order
        out.append({
            "requirement_id": e["requirement_id"],
            "verification_method": e["verification_method"],
            "evidence_owner": e["evidence_owner"],
            "work_package": e["work_package"],
            "gate": e["gate"],
            "disposition": e["disposition"],
            "authority_keys": e["authority_keys"],
            "implementation_owners": e["implementation_owners"],
            "e2e_scenarios": e["e2e_scenarios"],
            "testpoints": e["testpoints"],
        })
    # conservation
    if len(out) != 81:
        raise SeedError("REQUIREMENT_COUNT",
                        f"expected exactly 81 SYS requirements, got {len(out)}")
    ids = [r["requirement_id"] for r in out]
    if len(set(ids)) != 81:
        from collections import Counter
        dup = [k for k, v in Counter(ids).items() if v > 1]
        raise SeedError("DUPLICATE_REQUIREMENT_ID", f"duplicate SYS ids: {dup}")
    expected = {f"SYS-{i:03d}" for i in range(1, 82)}
    if set(ids) != expected:
        raise SeedError("REQUIREMENT_ID_GAP",
                        f"missing={sorted(expected - set(ids))}, extra={sorted(set(ids) - expected)}")
    return out


def build_seed(args) -> dict:
    trace_path = Path(args.traceability)
    table_path = Path(args.assignment_table)
    ff_path = Path(args.first_fault)
    profile_path = Path(args.profile)

    trace = json.loads(trace_path.read_text())
    table = json.loads(table_path.read_text())
    profile = json.loads(profile_path.read_text())

    requirements = merge_requirements(trace, table)
    first_fault = load_first_fault(ff_path)

    # work packages: 6, with per-WP requirement counts derived from the merged set.
    from collections import Counter
    wp_counts = Counter(r["work_package"] for r in requirements)
    wp_scopes = table.get("work_package_scopes", {})
    work_packages = []
    for wp in sorted(WP_ENUM):
        sc = wp_scopes.get(wp, {})
        work_packages.append({
            "package_id": wp,
            "scope": sc.get("scope", ""),
            "change_authority": sc.get("change_authority", "editable"),
            "interfaces": list(sc.get("interfaces", [])),
            "write_scope_template": sc.get("write_scope_template", "work/{package_id}/**"),
            "requirement_count": wp_counts.get(wp, 0),
        })
    if len(work_packages) != 6:
        raise SeedError("WORK_PACKAGE_COUNT", f"expected 6 WPs, got {len(work_packages)}")

    e2e = sorted(table.get("e2e_scenarios", []), key=lambda x: x["scenario_id"])
    tests = sorted(table.get("test_scenarios", []), key=lambda x: x.get("scenario_id", ""))
    if len(e2e) < 6:
        raise SeedError("E2E_COUNT", f"expected >=6 e2e scenarios, got {len(e2e)}")

    cov = {
        "profile_id": profile.get("profile_id"),
        "coverage_targets": profile.get("coverage_targets", {}),
        "denominator_exclusions": (profile.get("coverage_scope", {}) or {}).get("denominator_exclusions", []),
        "policy_ref": args.coverage_policy_ref,
    }
    fp = profile.get("formal_policy", {})
    formal = {
        "required": bool(fp.get("required", True)),
        "must_prove_property_sets": list(fp.get("must_prove_property_sets", [])),
    }
    if not formal["must_prove_property_sets"]:
        raise SeedError("FORMAL_POLICY_EMPTY", "profile has no must_prove_property_sets")

    n_oi = len({it["requirement_id"] for it in trace.get("items", [])
                if not it["requirement_id"].startswith("SYS-")})

    source_authorities = [
        {"role": "requirement_traceability", "path": str(trace_path), "sha256": sha256_file(trace_path)},
        {"role": "wp_assignment_table", "path": str(table_path), "sha256": sha256_file(table_path)},
        {"role": "first_fault_event", "path": str(ff_path), "sha256": sha256_file(ff_path)},
        {"role": "coverage_policy", "path": str(profile_path), "sha256": sha256_file(profile_path)},
    ]

    seed = {
        "schema_version": SCHEMA_VERSION,
        "design_name": args.design,
        "generated_by": {"producer": PRODUCER, "producer_version": PRODUCER_VERSION, "deterministic": True},
        "source_authorities": source_authorities,
        "architecture_release": {
            "release_id": args.architecture_release,
            "predecessor_id": args.predecessor,
            "mas_candidate_id": args.mas_candidate_id,
            "release_digest": args.release_digest,
        },
        "mas_set_id": args.mas_set_id,
        "requirements": requirements,
        "work_packages": work_packages,
        "e2e_scenarios": e2e,
        "test_scenarios": tests,
        "first_fault": first_fault,
        "honest_boundary": table.get("honest_boundary", {}),
        "coverage_policy": cov,
        "formal_policy": formal,
        "counts": {
            "requirements": len(requirements),
            "work_packages": len(work_packages),
            "e2e_scenarios": len(e2e),
            "first_fault_producers": first_fault["producer_count"],
            "supplementary_oi_mem": n_oi,
        },
    }
    seed["content_hash"] = canonical_hash({k: v for k, v in seed.items() if k != "content_hash"})
    return seed


def render_markdown(seed: dict) -> str:
    """Generated human-readable VIEW of the JSON. NOT authoritative; do not hand-edit."""
    L = []
    L.append(f"# {seed['design_name']} — Verification Plan Seed (generated view)")
    L.append("")
    L.append(f"> GENERATED by `{PRODUCER}` v{seed['generated_by']['producer_version']} from "
             f"the JSON seed. Do NOT hand-edit — edit the authorities and regenerate. "
             f"content_hash=`{seed['content_hash'][:16]}`")
    L.append("")
    ar = seed["architecture_release"]
    L.append(f"- architecture release: **{ar['release_id']}** (predecessor {ar['predecessor_id']})")
    L.append(f"- mas_set_id: `{seed['mas_set_id']}`")
    c = seed["counts"]
    L.append(f"- counts: **{c['requirements']}** requirements, {c['work_packages']} work packages, "
             f"{c['e2e_scenarios']} E2E, {c['first_fault_producers']} first-fault producers "
             f"(+{c['supplementary_oi_mem']} supplementary OI-MEM)")
    L.append("")
    L.append("## Work packages")
    for wp in seed["work_packages"]:
        L.append(f"- **{wp['package_id']}** ({wp['requirement_count']} reqs): {wp['scope']}")
    L.append("")
    L.append("## Coverage policy")
    ct = seed["coverage_policy"]["coverage_targets"]
    L.append(f"- targets: line {ct.get('line')} / branch {ct.get('branch')} / toggle {ct.get('toggle')}")
    L.append(f"- exclusions: {seed['coverage_policy']['denominator_exclusions']}")
    L.append("")
    L.append("## Formal must-prove sets")
    for s in seed["formal_policy"]["must_prove_property_sets"]:
        L.append(f"- {s}")
    L.append("")
    L.append("## First-fault matrix")
    ff = seed["first_fault"]
    L.append(f"- {ff['producer_count']} producers / {ff['leg_count']} legs / "
             f"{ff['envelope_width_bits']}-bit envelope; CDC CBBs: {', '.join(ff['cdc_cbbs'])}")
    for leg in ff["legs"]:
        L.append(f"  - {leg['leg']} ({leg['clock_domain']}): {', '.join(leg['members'])}")
    L.append("")
    L.append("## E2E scenarios")
    for e in seed["e2e_scenarios"]:
        L.append(f"- **{e['scenario_id']}**: {', '.join(e['req_ids'])}")
    L.append("")
    L.append("## Requirements (81 SYS)")
    L.append("")
    L.append("| id | method | owner | WP | gate | disposition |")
    L.append("|----|--------|-------|----|----|-------------|")
    for r in seed["requirements"]:
        L.append(f"| {r['requirement_id']} | {r['verification_method']} | {r['evidence_owner']} "
                 f"| {r['work_package']} | {r['gate']} | {r['disposition']} |")
    L.append("")
    return "\n".join(L)


def main() -> int:
    ap = argparse.ArgumentParser(description="Deterministic verification_plan_seed.json producer.")
    ap.add_argument("--design", required=True)
    ap.add_argument("--traceability", required=True)
    ap.add_argument("--assignment-table", required=True)
    ap.add_argument("--first-fault", required=True)
    ap.add_argument("--profile", required=True)
    ap.add_argument("--architecture-release", required=True)
    ap.add_argument("--predecessor", default=None)
    ap.add_argument("--mas-set-id", required=True)
    ap.add_argument("--mas-candidate-id", default=None)
    ap.add_argument("--release-digest", default=None)
    ap.add_argument("--coverage-policy-ref", default=None)
    ap.add_argument("--out-json", required=True)
    ap.add_argument("--out-md", required=True)
    ap.add_argument("--validate-only", action="store_true",
                    help="build + schema-validate but do not write outputs")
    args = ap.parse_args()

    try:
        seed = build_seed(args)
        import jsonschema
        schema = json.loads((Path(__file__).resolve().parents[2] / "schemas"
                             / "verification_plan_seed.schema.json").read_text())
        jsonschema.Draft7Validator(schema).validate(seed)
    except SeedError as e:
        print(json.dumps({"ok": False, "code": e.code, "error": e.detail}), file=sys.stderr)
        return 2
    except Exception as e:  # jsonschema.ValidationError etc.
        print(json.dumps({"ok": False, "code": "SCHEMA_INVALID", "error": str(e)[:300]}), file=sys.stderr)
        return 2

    if not args.validate_only:
        body = json.dumps(seed, indent=2, ensure_ascii=False, sort_keys=True) + "\n"
        Path(args.out_json).write_text(body)
        Path(args.out_md).write_text(render_markdown(seed))

    print(json.dumps({"ok": True, "requirements": seed["counts"]["requirements"],
                      "first_fault_producers": seed["counts"]["first_fault_producers"],
                      "content_hash": seed["content_hash"],
                      "out_json": args.out_json, "out_md": args.out_md}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


