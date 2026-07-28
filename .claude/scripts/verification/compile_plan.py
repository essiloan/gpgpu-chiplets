#!/home/s8/Babel/.venv/bin/python
"""compile_plan.py — the P0 plan-compiler (refactor plan §5.1 / §11.1 / §14.2).

FALSE-GREEN PREVENTED (§5.1): the old `run_gen_plan.py` handed only `mas.json` to a
renderer that read two top-level fields; for the 18-module MAS those fields are empty, so
"0 scenario" still PASSed and the plan was effectively invented by the agent. This compiler
instead consumes the AUTHORITATIVE inputs and is FAIL-CLOSED:

  - verification_profile          (§11.1: the ONLY threshold/method authority)
  - verification_plan_seed        (machine-readable canonical seed; markdown is a view only)
  - requirement_traceability      (75-SYS REQ ids + evidence owner/domain)
  - mas.json digest               (design source-of-truth binding)
  - RTL source manifest           (ordered file list + per-file digest, §12.4)

Contract rules enforced here:
  * every input must exist, be readable, and be fresh (digest recomputed, not trusted);
  * thresholds/methods come ONLY from the profile — never hardcoded, never max/min-picked;
  * conflicting coverage numbers across sources ⇒ hard block, list every source (§5.10);
  * if the profile requires tests but the compiled expected package set is empty ⇒ contract
    failure (§14.2 — an empty expected set can never satisfy fan-in);
  * output plan_id is a digest over the resolved inputs so every downstream stage joins one
    authority instead of re-deriving intent.

Emits verification_plan.json (verification_plan.schema.json) + work_packages.json
(verification_work_packages.schema.json). Exit 0 only when a valid, non-contradictory,
non-empty plan was compiled; exit 1 on any contract failure with a typed reason.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path


def _sha256_file(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _load_json(path: Path) -> tuple[dict | list | None, str | None]:
    """Return (obj, error). Fail-closed: missing/unreadable/empty ⇒ error, never {}."""
    if not path.is_file():
        return None, f"MISSING_INPUT:{path}"
    try:
        text = path.read_text(errors="replace")
    except OSError as e:  # noqa: BLE001
        return None, f"UNREADABLE_INPUT:{path}:{e}"
    if not text.strip():
        return None, f"EMPTY_INPUT:{path}"
    try:
        return json.loads(text), None
    except json.JSONDecodeError as e:
        return None, f"MALFORMED_JSON:{path}:{e}"


def _profile_thresholds(profile: dict) -> tuple[dict, list[str]]:
    """Extract coverage goals ONLY from the profile. No hardcoded fallback numbers — a
    missing threshold is a contract error, not a silently-defaulted 100/95/90 (§5.10)."""
    errors: list[str] = []
    goals = profile.get("coverage_goals")
    if goals is None:
        # accept a flat {coverage_targets:{functional,line,branch,toggle}} shape too
        ct = profile.get("coverage_targets")
        if isinstance(ct, dict):
            goals = [{"metric": k, "target": v, "scope": profile.get("scope", "system")}
                     for k, v in ct.items()]
    if not goals:
        errors.append("PROFILE_NO_COVERAGE_GOALS")
        return {}, errors
    resolved: dict[str, dict] = {}
    for g in goals:
        metric = g.get("metric")
        target = g.get("target")
        if metric is None or target is None:
            errors.append(f"PROFILE_GOAL_INCOMPLETE:{g}")
            continue
        resolved[str(metric)] = {"metric": str(metric), "target": target,
                                 "scope": g.get("scope", profile.get("scope", "system"))}
    return resolved, errors


def _detect_threshold_conflicts(profile_goals: dict, seed: dict,
                                traceability: dict) -> list[str]:
    """§5.10: if any other source carries a coverage number that DISAGREES with the profile,
    block and list the sources. The compiler never selects max/min — it refuses."""
    conflicts: list[str] = []
    other_sources = {
        "plan_seed": (seed or {}).get("coverage_goals") or (seed or {}).get("coverage_targets"),
        "traceability": (traceability or {}).get("coverage_targets"),
    }
    for src_name, src_goals in other_sources.items():
        if not src_goals:
            continue
        norm = (src_goals if isinstance(src_goals, dict)
                else {g.get("metric"): g.get("target") for g in src_goals if isinstance(g, dict)})
        for metric, target in norm.items():
            pg = profile_goals.get(str(metric))
            if pg is not None and pg["target"] != target:
                conflicts.append(
                    f"COVERAGE_CONFLICT metric={metric} profile={pg['target']} {src_name}={target}")
    return conflicts


_VALID_OWNERS = {"dynamic", "formal", "coverage", "review", "architecture"}


def _verify_seed_binding(seed: dict, seed_path: Path) -> list[str]:
    """A released verification_plan_seed declares source_authorities[] with sha256 and a
    content_hash. Re-verify: (a) each declared source authority still hashes to its recorded
    value on disk (byte-binding to the released architecture inputs); (b) the seed's own
    content_hash is a fixed point over its body. A run-local seed that fails either check is
    rejected — it is not byte-bound to the active architecture release. Fail-closed."""
    errors: list[str] = []
    if not isinstance(seed, dict) or not seed.get("source_authorities"):
        return errors  # legacy/plain seed — no binding claim to verify
    for sa in seed.get("source_authorities", []):
        p = Path(sa.get("path", ""))
        want = sa.get("sha256")
        got = _sha256_file(p)
        if got is None:
            errors.append(f"SEED_AUTHORITY_MISSING:{sa.get('role')}:{p}")
        elif want and want != got:
            errors.append(f"SEED_AUTHORITY_STALE:{sa.get('role')} want={want[:12]} got={got[:12]}")
    ch = seed.get("content_hash")
    if ch:
        body = {k: v for k, v in seed.items() if k != "content_hash"}
        rec = hashlib.sha256(
            json.dumps(body, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()
        ).hexdigest()
        if rec != ch:
            errors.append(f"SEED_CONTENT_HASH_MISMATCH: stored={ch[:12]} recomputed={rec[:12]} "
                          "(seed was hand-edited or is not the released projection)")
    return errors


def _select_requirements_schema(seed: dict, traceability: dict) -> tuple[str, list, dict]:
    """Pick the requirement source shape explicitly and FAIL-CLOSED on an unknown shape — never
    silently default a missing collection to an empty plan (the BLOCKED_INPUT 81->0 bug).

    Returns (schema_version, raw_items, diagnostics_seed). Recognized shapes, in priority:
      A. released verification_plan_seed v>=1.0.0 with requirements[] carrying resolved
         {requirement_id, evidence_owner, work_package, gate, verification_method}. This is the
         canonical projection — preferred.
      B. legacy consumer shape: traceability.requirements[]/reqs[] with {req_id, evidence_owner}.
      C. canonical ARCH-H traceability: items[].{requirement_id, verification_method} — recognized
         but NOT self-sufficient (no evidence_owner/work_package); requires the seed to supply the
         classification. If neither the seed nor a legacy shape is present, this is a typed reject,
         NOT a 0-requirement pass."""
    sv = str((seed or {}).get("schema_version", ""))
    if isinstance(seed, dict) and seed.get("requirements") and sv.startswith("1."):
        return ("verification_plan_seed/" + sv, seed["requirements"], {"source": "released_seed"})
    legacy = (traceability or {}).get("requirements") or (traceability or {}).get("reqs")
    if legacy:
        return ("legacy_traceability", legacy, {"source": "legacy_traceability"})
    if isinstance(traceability, dict) and traceability.get("items"):
        # canonical ARCH-H shape present but no seed classification -> explicit reject
        return ("canonical_items_no_classification", traceability["items"], {"source": "canonical_items"})
    return ("unknown", [], {"source": "none"})


def _compile_requirements(seed: dict, traceability: dict) -> tuple[list[dict], list[str], dict]:
    """Map each REQ to an evidence owner from the RELEASED SEED projection (schema-aware). Returns
    (requirements, errors, diagnostics). verified/closed status is NOT invented (§5.11).

    Diagnostics (the round's required machine-readable contract):
      input_count, output_count, dropped_count, duplicate_count, missing_fields, unknown_ids,
      selected_schema_version.
    Never defaults a missing collection to an empty plan; rejects unknown shapes explicitly."""
    errors: list[str] = []
    sv, raw_items, dsel = _select_requirements_schema(seed, traceability)
    diag = {"selected_schema_version": sv, "source": dsel["source"],
            "input_count": len(raw_items), "output_count": 0, "dropped_count": 0,
            "duplicate_count": 0, "missing_fields": [], "unknown_ids": []}

    if sv == "unknown":
        errors.append("REQ_SCHEMA_UNKNOWN: no recognized requirement collection in seed or "
                      "traceability (refusing to emit a 0-requirement plan)")
        return [], errors, diag
    if sv == "canonical_items_no_classification":
        errors.append("REQ_SCHEMA_NEEDS_SEED: canonical traceability items[] present but no "
                      "released verification_plan_seed with resolved evidence_owner/work_package "
                      "— cannot classify (refusing silent 0-requirement fallback)")
        return [], errors, diag

    out: list[dict] = []
    seen: dict[str, int] = {}
    for r in raw_items:
        rid = r.get("requirement_id") or r.get("req_id") or r.get("id")
        if not rid:
            diag["missing_fields"].append("requirement_id")
            diag["dropped_count"] += 1
            errors.append(f"REQ_MISSING_ID:{r}")
            continue
        owner = r.get("evidence_owner") or r.get("owner")
        if owner not in _VALID_OWNERS:
            diag["dropped_count"] += 1
            diag["missing_fields"].append(f"{rid}:evidence_owner")
            errors.append(f"REQ_BAD_OWNER req={rid} owner={owner!r} (must be {sorted(_VALID_OWNERS)})")
            continue
        seen[str(rid)] = seen.get(str(rid), 0) + 1
        entry = {"req_id": str(rid), "evidence_owner": owner}
        for k_src, k_dst in (("work_package", "work_package"), ("verification_method", "verification_method"),
                             ("gate", "gate"), ("disposition", "disposition"), ("domain", "domain")):
            if r.get(k_src):
                entry[k_dst] = r[k_src]
        if r.get("testpoints"):
            entry["testpoints"] = list(r["testpoints"])
        if r.get("e2e_scenarios"):
            entry["e2e_scenarios"] = list(r["e2e_scenarios"])
        out.append(entry)

    dups = {k: v for k, v in seen.items() if v > 1}
    diag["duplicate_count"] = len(dups)
    if dups:
        errors.append(f"REQ_DUPLICATE_ID: {sorted(dups)}")
    diag["output_count"] = len(out)
    return out, errors, diag


def _compile_work_packages(seed: dict, profile: dict,
                           run_root: str | None = None) -> tuple[list[dict], list[str]]:
    """Compile work packages from the seed. change_authority=frozen ⇒ empty write_scope
    (frozen black box); editable ⇒ must declare write_scope globs. A released seed carries a
    run-tag-agnostic `write_scope_template` (with {package_id}); expand it against run_root so
    the seed itself stays run-independent."""
    errors: list[str] = []
    wps_in = (seed or {}).get("work_packages") or (profile or {}).get("work_packages") or []
    out: list[dict] = []
    for wp in wps_in:
        pid = wp.get("package_id")
        scope = wp.get("scope")
        auth = wp.get("change_authority")
        if not pid or not scope or auth not in ("frozen", "editable"):
            errors.append(f"WP_INCOMPLETE:{wp}")
            continue
        entry: dict = {"package_id": str(pid), "scope": str(scope), "change_authority": auth}
        if wp.get("interfaces"):
            entry["interfaces"] = list(wp["interfaces"])
        ws = list(wp.get("write_scope") or [])
        # expand the run-relative template when no literal write_scope was given
        if not ws and wp.get("write_scope_template") and run_root:
            tmpl = str(wp["write_scope_template"]).replace("{package_id}", str(pid))
            ws = [str(Path(run_root) / tmpl)]
        if auth == "frozen" and ws:
            errors.append(f"WP_FROZEN_HAS_WRITE_SCOPE:{pid}")
            continue
        entry["write_scope"] = ws if auth == "editable" else []
        if auth == "editable" and not entry["write_scope"]:
            errors.append(f"WP_EDITABLE_NO_WRITE_SCOPE:{pid}")
            continue
        out.append(entry)
    return out, errors


def compile_plan(profile_path: Path, seed_path: Path, traceability_path: Path,
                 mas_path: Path, rtl_manifest_path: Path, src_root: Path | None = None,
                 run_root: Path | None = None) -> dict:
    """Return {valid, plan, work_packages, errors, plan_id}. valid=False ⇒ no plan emitted.

    src_root: directory the RTL manifest's per-file paths are relative to (e.g. designs/<name>).
    The RTL release worker emits designs/<name>/rtl_artifact.json whose outputs[] paths are
    design-relative; without a root the freshness check resolves them against CWD and spuriously
    reports RTL_SRC_MISSING. Defaults to the manifest file's own parent directory."""
    errors: list[str] = []

    profile, e = _load_json(profile_path)
    if e:
        errors.append(e)
    seed, e = _load_json(seed_path)
    if e:
        errors.append(e)
    traceability, e = _load_json(traceability_path)
    if e:
        errors.append(e)
    mas_digest = _sha256_file(mas_path)
    if mas_digest is None:
        errors.append(f"MISSING_INPUT:{mas_path}")
    rtl_manifest, e = _load_json(rtl_manifest_path)
    if e:
        errors.append(e)

    # Any input failure is fatal — never compile a plan from thin air (§5.1).
    if errors:
        return {"valid": False, "errors": errors, "plan_id": None}

    # These inputs must be JSON objects; a top-level array is a malformed contract (fail-closed).
    for label, obj in (("profile", profile), ("seed", seed),
                       ("traceability", traceability), ("rtl_manifest", rtl_manifest)):
        if obj is not None and not isinstance(obj, dict):
            errors.append(f"INPUT_NOT_OBJECT:{label}")
    if errors:
        return {"valid": False, "errors": errors, "plan_id": None}

    profile = profile if isinstance(profile, dict) else {}
    seed = seed if isinstance(seed, dict) else {}
    traceability = traceability if isinstance(traceability, dict) else {}
    rtl_manifest = rtl_manifest if isinstance(rtl_manifest, dict) else {}

    # RTL source manifest freshness: verify each listed file's digest against disk (§12.4).
    # Accept any of the equivalent manifest shapes: a dedicated source manifest
    # (build_source_manifest.py → files[]) OR the canonical RTL handoff artifact
    # (assemble_rtl_report.py → outputs[]), both carrying {path, sha256}. Paths are resolved
    # against src_root (design-relative), falling back to the manifest's own directory.
    root = Path(src_root) if src_root is not None else rtl_manifest_path.parent
    stale: list[str] = []
    manifest_files = ((rtl_manifest or {}).get("files")
                      or (rtl_manifest or {}).get("sources")
                      or (rtl_manifest or {}).get("outputs") or [])
    if not manifest_files:
        errors.append("RTL_MANIFEST_EMPTY")
    for entry in manifest_files:
        raw = entry.get("path", "")
        fp = Path(raw)
        if not fp.is_absolute():
            fp = root / fp
        want = entry.get("sha256") or entry.get("digest")
        got = _sha256_file(fp)
        if got is None:
            stale.append(f"RTL_SRC_MISSING:{fp}")
        elif want and want != got:
            stale.append(f"RTL_SRC_STALE:{fp} want={want[:12]} got={got[:12]}")
    if stale:
        errors.extend(stale)

    profile_goals, gerr = _profile_thresholds(profile)
    errors.extend(gerr)

    conflicts = _detect_threshold_conflicts(profile_goals, seed, traceability)
    errors.extend(conflicts)

    # Seed byte-binding (§: reject a run-local seed not bound to the active architecture release).
    # When the seed declares source_authorities, re-verify each hash against disk so a stale or
    # hand-edited run-local seed cannot masquerade as the released projection.
    seed_binding_errors = _verify_seed_binding(seed, seed_path)
    errors.extend(seed_binding_errors)

    requirements, rerr, req_diag = _compile_requirements(seed, traceability)
    errors.extend(rerr)

    work_packages, werr = _compile_work_packages(seed, profile,
                                                  str(run_root) if run_root else None)
    errors.extend(werr)

    # Conservation: input == output == the seed's declared requirement count, dropped == 0.
    declared = None
    if isinstance(seed, dict):
        declared = ((seed.get("counts") or {}).get("requirements")
                    if isinstance(seed.get("counts"), dict) else None)
    if declared is not None:
        if req_diag["output_count"] != declared:
            errors.append(f"REQ_CONSERVATION: output_count={req_diag['output_count']} != "
                          f"seed.counts.requirements={declared}")
        if req_diag["dropped_count"] != 0:
            errors.append(f"REQ_DROPPED: dropped_count={req_diag['dropped_count']} (must be 0)")

    # §14.2: if the profile requires tests, an empty expected package set is a contract
    # failure — fan-in over an empty expected set can never be satisfied honestly.
    requires_tests = bool(profile.get("requires_tests", True))
    if requires_tests and not work_packages:
        errors.append("CONTRACT_EMPTY_EXPECTED_SET (profile requires tests, 0 packages compiled)")

    if errors:
        return {"valid": False, "errors": errors, "plan_id": None}

    # plan_id: digest over the resolved authoritative inputs (§12.5 join key).
    plan_body = json.dumps({
        "profile_sha": _sha256_file(profile_path),
        "seed_sha": _sha256_file(seed_path),
        "traceability_sha": _sha256_file(traceability_path),
        "mas_sha": mas_digest,
        "rtl_manifest_sha": _sha256_file(rtl_manifest_path),
    }, sort_keys=True)
    plan_id = hashlib.sha256(plan_body.encode()).hexdigest()

    coverage_goals = list(profile_goals.values())

    test_scenarios = []
    for sc in (seed.get("test_scenarios") or []):
        if sc.get("scenario_id"):
            test_scenarios.append({"scenario_id": sc["scenario_id"],
                                   "req_ids": list(sc.get("req_ids", [])),
                                   "description": sc.get("description", "")})
    e2e_scenarios = []
    for sc in (seed.get("e2e_scenarios") or []):
        if sc.get("scenario_id"):
            e2e_scenarios.append({"scenario_id": sc["scenario_id"],
                                  "description": sc.get("description", ""),
                                  "req_ids": list(sc.get("req_ids", []))})

    diagnostics = {
        "input_count": req_diag["input_count"],
        "output_count": req_diag["output_count"],
        "dropped_count": req_diag["dropped_count"],
        "duplicate_count": req_diag["duplicate_count"],
        "missing_fields": req_diag["missing_fields"],
        "unknown_ids": req_diag["unknown_ids"],
        "selected_schema_version": req_diag["selected_schema_version"],
        "source_hashes": {
            "profile": _sha256_file(profile_path),
            "seed": _sha256_file(seed_path),
            "traceability": _sha256_file(traceability_path),
            "mas": mas_digest,
            "rtl_manifest": _sha256_file(rtl_manifest_path),
        },
    }
    plan = {
        "schema_version": "1.0",
        "plan_id": plan_id,
        "requirements": requirements,
        "work_packages": work_packages,
        "test_scenarios": test_scenarios,
        "coverage_goals": coverage_goals,
        "clock_reset_contract": seed.get("clock_reset_contract"),
        "e2e_scenarios": e2e_scenarios,
        "diagnostics": diagnostics,
    }
    wp_doc = {"schema_version": "1.0", "packages": work_packages}
    return {"valid": True, "errors": [], "plan_id": plan_id,
            "plan": plan, "work_packages": wp_doc, "diagnostics": diagnostics}


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Compile the machine-readable verification plan from authoritative inputs "
                    "(profile/seed/traceability/mas/rtl-manifest). Fail-closed (refactor plan §5.1).")
    ap.add_argument("--profile", required=True, help="verification_profile.json (threshold/method authority)")
    ap.add_argument("--plan-seed", required=True, help="verification_plan_seed.json (canonical seed)")
    ap.add_argument("--traceability", required=True, help="requirement_traceability.json/yaml-as-json")
    ap.add_argument("--mas", required=True, help="mas.json (design source of truth)")
    ap.add_argument("--rtl-manifest", required=True, help="RTL source manifest JSON (ordered files + digests); accepts files[]/sources[]/outputs[]")
    ap.add_argument("--src-root", default=None, help="directory the manifest's per-file paths are relative to (e.g. designs/<name>); defaults to the manifest's own directory")
    ap.add_argument("--out-plan", required=True, help="verification_plan.json output path")
    ap.add_argument("--out-work-packages", required=True, help="work_packages.json output path")
    args = ap.parse_args()

    # run_root: where per-WP work dirs live for this run — the plan output's parent's parent
    # (runs/<tag>/contract/verification_plan.json → runs/<tag>). Falls back to the plan dir.
    plan_dir = Path(args.out_plan).parent
    run_root = plan_dir.parent if plan_dir.name == "contract" else plan_dir
    result = compile_plan(Path(args.profile), Path(args.plan_seed),
                          Path(args.traceability), Path(args.mas), Path(args.rtl_manifest),
                          Path(args.src_root) if args.src_root else None, run_root)

    if not result["valid"]:
        # Fail-closed: DO NOT write a plan artifact on contract failure.
        print(json.dumps({"valid": False, "errors": result["errors"], "plan_id": None}, indent=2))
        return 1

    Path(args.out_plan).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out_plan).write_text(json.dumps(result["plan"], indent=2))
    Path(args.out_work_packages).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out_work_packages).write_text(json.dumps(result["work_packages"], indent=2))
    print(json.dumps({"valid": True, "plan_id": result["plan_id"],
                      "requirements": len(result["plan"]["requirements"]),
                      "work_packages": len(result["work_packages"]["packages"]),
                      "coverage_goals": len(result["plan"]["coverage_goals"]),
                      "out_plan": args.out_plan,
                      "out_work_packages": args.out_work_packages}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
