#!/home/s8/Babel/.venv/bin/python
"""assemble_verification_stage_report.py — deterministic, schema-driven verification
stage-report emitter (cadence_harness verification refactor — harness change HV-EMIT-01).

The verification spine had per-stage schemas (verif_<stage>_report.schema.json) and consumers
(build_release_flow_join / validate_stage / fanin / assemble_release) but NO producer that
WRITES the stage envelope. This tool is that producer, mirroring the RTL/synth/arch
assemble_*_report.py pattern.

Contract (refactor plan §8.x + the authorizing harness round):
  worker → assemble_verification_stage_report (SEAL) → build_release_flow_join → fanin →
  assemble_release → promote_release
No exemption, no alternate release path.

Binding principles (fail-closed):
  * The caller supplies MEASURED evidence (metrics, inputs/outputs + sha256, candidate vector).
    The caller may NOT assert a stage verdict — `status` is COMPUTED here from binding checks;
    a caller-supplied conflicting status is rejected (CALLER_ASSERTED_VERDICT).
  * Evidence is accepted only if every declared input/output hash re-computes exactly, every
    path resolves INSIDE the run-root or candidate-root (no escape, no worktree fallback), and
    the candidate identity matches the bound flow candidate (freshness).
  * OPEN / UNDETERMINED / NOT_RUN / timeout / empty / stale / candidate-mismatch → the verdict
    is partial/blocked/failed/not_run, NEVER upgraded to passed.
  * Output is canonical JSON (sorted keys), written atomically, and schema-valid BEFORE write.
  * Idempotent: identical inputs reproduce an identical output byte-for-byte (no wall-clock;
    timestamps are carried from the evidence, not injected).

Usage:
  assemble_verification_stage_report.py \
      --stage dynamic --evidence <evidence.json> --run-root <runs/<tag>> \
      --candidate-manifest <RTL-C-XXXX/manifest.json> [--profile <profile.json>] \
      --out <runs/<tag>/regression/verif_dynamic_report.json>

`--evidence` is a SINGLE structured JSON file (or --evidence-list, a newline-delimited list
file). Shell $ARGS word-splitting of a space-joined path string is prohibited by construction.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

SCHEMA_DIR = Path(__file__).resolve().parents[2] / "schemas"
ENVELOPE = "verif_stage_envelope.schema.json"
HARNESS_CHANGE_ID = "HV-EMIT-01"
HARNESS_VERSION = "1.0.0"

# stage -> (artifact_type, canonical stage-dir under run-root)
STAGE_SPEC = {
    "contract": ("verif_contract_report", "contract"),
    "env": ("verif_env_report", "env"),
    "test_package": ("verif_test_package_report", "test_package"),
    "dynamic": ("verif_dynamic_report", "regression"),
    "formal": ("verif_formal_report", "formal"),
    "coverage": ("verif_coverage_report", "coverage"),
}

TERMINAL_STATUSES = {"passed", "failed", "blocked", "partial", "not_run", "tool_error"}


class EvidenceError(Exception):
    """Fail-closed rejection with a typed code."""

    def __init__(self, code: str, detail: str):
        super().__init__(f"{code}: {detail}")
        self.code = code
        self.detail = detail


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def load_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text())
    except FileNotFoundError as e:
        raise EvidenceError("EVIDENCE_MISSING", f"file not found: {path}") from e
    except json.JSONDecodeError as e:
        raise EvidenceError("EVIDENCE_MALFORMED", f"{path}: {e}") from e


def load_stage_schema(artifact_type: str) -> dict:
    """Load the per-stage schema and splice the envelope inline (harness validators use plain
    jsonschema with NO cross-file $ref resolver — mirror validate_stage.load_stage_schema)."""
    fname = f"{artifact_type}.schema.json"
    spath = SCHEMA_DIR / fname
    if not spath.is_file():
        raise EvidenceError("SCHEMA_MISSING", f"no schema at {spath}")
    schema = json.loads(spath.read_text())
    if "allOf" in schema:
        env = json.loads((SCHEMA_DIR / ENVELOPE).read_text())
        spliced = []
        for a in schema["allOf"]:
            if isinstance(a, dict) and str(a.get("$ref", "")).endswith(ENVELOPE):
                spliced.append(env)
            else:
                spliced.append(a)
        schema["allOf"] = spliced
    return schema


def _resolve_inside(path_str: str, roots: list[Path]) -> Path:
    """Resolve path_str and assert it lives inside one of `roots`. Rejects escapes and
    worktree fallback (a path under .claude/worktrees or outside the run/candidate roots)."""
    p = Path(path_str)
    if not p.is_absolute():
        # relative paths are resolved against the FIRST root (the run-root) deterministically
        p = (roots[0] / p)
    rp = p.resolve()
    for root in roots:
        try:
            rp.relative_to(root.resolve())
            return rp
        except ValueError:
            continue
    raise EvidenceError("PATH_ESCAPE",
                        f"{path_str} resolves to {rp}, outside allowed roots {[str(r) for r in roots]}")


def verify_evidence_hashes(items: list, roots: list[Path], kind: str) -> None:
    """Every declared input/output must exist inside a root and re-hash to the declared sha256.
    A declared-but-modified or missing artifact fails closed."""
    for it in items or []:
        if not isinstance(it, dict) or "path" not in it or "sha256" not in it:
            raise EvidenceError("EVIDENCE_FIELD_MISSING",
                                f"{kind} item missing path/sha256: {it!r}")
        rp = _resolve_inside(it["path"], roots)
        if not rp.is_file():
            raise EvidenceError("EVIDENCE_MISSING", f"{kind} artifact absent: {it['path']}")
        actual = sha256_file(rp)
        if actual != it["sha256"]:
            raise EvidenceError("EVIDENCE_HASH_MISMATCH",
                                f"{kind} {it['path']}: declared {it['sha256'][:12]} != actual {actual[:12]}")


def load_candidate_binding(manifest_path: Path) -> dict:
    """Read the sealed candidate manifest and return the identity vector the stage report
    must bind to. The manifest is authority for rtl_candidate_id + digest + source sha."""
    m = load_json(manifest_path)
    digest = m.get("candidate_digest") or m.get("digest") or m.get("sha256")
    rtl_cid = m.get("candidate_id") or m.get("id") or m.get("rtl_candidate_id")
    # candidate_id is not always a manifest field; fall back to the parent dir name (RTL-C-XXXX)
    if not rtl_cid:
        rtl_cid = manifest_path.parent.name
    sources = m.get("sources", m.get("files", []))
    return {
        "rtl_candidate_id": rtl_cid,
        "candidate_digest": digest,
        "source_count": len(sources),
        "source_manifest_sha256": m.get("source_manifest_sha256"),
    }


def compute_verdict(stage: str, evidence: dict, profile: dict | None) -> tuple[str, list[str]]:
    """Compute the stage status from BINDING checks over measured metrics. Returns
    (status, reasons). The caller may not assert PASS; a non-terminal metric state can only
    yield partial/blocked/failed/not_run — never passed. reasons explains any non-pass.

    Precedence: an explicit non-pass evidence.observed_status (tool_error/blocked/not_run/
    timeout) is honored downward; PASS is only ever *earned* by the metric gate."""
    reasons: list[str] = []
    metrics = evidence.get("metrics", {}) or {}

    # A worker/runner may report a hard infrastructure state that pre-empts the metric gate.
    observed = evidence.get("observed_status")
    if observed in ("tool_error", "blocked", "not_run", "cancelled"):
        return observed if observed != "cancelled" else "blocked", [f"observed_status={observed}"]
    if evidence.get("timeout") is True or observed == "timeout":
        return "blocked", ["job/proof timed out — never a pass"]

    if stage == "dynamic":
        jc = metrics.get("job_count")
        jp = metrics.get("jobs_passed")
        jf = metrics.get("jobs_failed")
        jnr = metrics.get("jobs_not_run")
        if None in (jc, jp, jf, jnr):
            return "partial", ["dynamic metrics incomplete (job_count/passed/failed/not_run)"]
        requires_tests = (profile or {}).get("requires_tests", True)
        if requires_tests and jc == 0:
            return "failed", ["profile requires tests but job_count==0 (all([]) is not a pass)"]
        if jf > 0:
            reasons.append(f"{jf} job(s) failed")
        if jnr > 0:
            reasons.append(f"{jnr} job(s) not_run (missing evidence != pass)")
        if jp + jf + jnr != jc:
            reasons.append(f"count conservation broken: {jp}+{jf}+{jnr} != {jc}")
        return ("passed" if not reasons else "failed"), reasons

    if stage == "formal":
        mpt = metrics.get("must_prove_total")
        mpp = metrics.get("must_prove_proven")
        und = metrics.get("undetermined")
        vac = metrics.get("vacuous")
        fal = metrics.get("falsified")
        # HV-FORMAL-RECON-01 (2026-07-25): separate must-prove falsifications (real RTL
        # defects routed to rtl-needs-fix) from diagnostic/second-order falsifications
        # (verification-owned property/harness debt routed to verif-needs-fix). The prior
        # code emitted "functional defect" for ANY falsified>0, which mislabeled SVA-spec
        # / sampling-phase / diagnostic-property CEX as RTL bugs and caused downstream
        # routing to the wrong owner. The release worker (bba-verif-release) still
        # blocks acceptance on any non-zero falsified count; this fix only changes the
        # VERDICT REASON and the typed ROUTE, not the gate.
        mpf = metrics.get("must_prove_falsified", 0)
        if None in (mpt, mpp, und, vac, fal):
            return "partial", ["formal metrics incomplete"]
        # Conservation: must_prove counts must be self-consistent.
        if mpf > mpt:
            reasons.append(f"must_prove_falsified {mpf} > must_prove_total {mpt} (impossible)")
        if mpp + mpf > mpt:
            reasons.append(f"must_prove_proven {mpp} + must_prove_falsified {mpf} > "
                           f"must_prove_total {mpt} (conservation broken)")
        # Functional-defect label is reserved for must-prove CEX only.
        if mpf > 0:
            return "failed", [f"{mpf} must-prove falsified (counterexample) — functional defect"]
        if fal > 0:
            # Diagnostic/second-order falsification: verification-owned debt.
            return "blocked", [f"{fal} falsified (counterexample) — verification-owned "
                               f"property/harness debt (must_prove_falsified=0; "
                               f"disposition per cex_register.json)"]
        if mpp < mpt:
            reasons.append(f"must_prove_proven {mpp} < must_prove_total {mpt} "
                           f"(undetermined={und}, vacuous={vac} are NOT proofs)")
        return ("passed" if not reasons else "blocked"), reasons

    if stage == "coverage":
        # thresholds come from the profile authority; never hardcoded/lowered here.
        tgt = (profile or {}).get("coverage_targets", {})
        if not tgt:
            return "partial", ["no coverage_targets in profile — cannot gate"]
        # Per-axis measured values live in `axis_values` (a stage-report convenience mirror of
        # the coverage ledger). `critical_holes` must be 0. Both gate the verdict.
        axis_values = evidence.get("axis_values", {}) or {}
        ch = metrics.get("critical_holes")
        if ch is None:
            return "partial", ["critical_holes not measured (unknown != pass)"]
        if ch > 0:
            reasons.append(f"{ch} critical coverage hole(s)")
        if not axis_values:
            reasons.append("no per-axis measured values supplied (unknown != pass)")
        for axis, need in tgt.items():
            got = axis_values.get(axis)
            if got is None:
                reasons.append(f"{axis}: no measured value (unknown != pass)")
            elif got < need:
                reasons.append(f"{axis}: {got} < target {need}")
        return ("passed" if not reasons else "blocked"), reasons

    if stage in ("contract", "env", "test_package"):
        # These gate on explicit worker qualification, not a numeric metric. A worker must
        # supply observed_status='passed' AND the required qualification booleans; otherwise
        # the stage stays partial/blocked. PASS is still not free — it requires the checks.
        quals = evidence.get("qualifications", {}) or {}
        failed = [k for k, v in quals.items() if v is not True]
        if observed == "passed" and not failed:
            return "passed", []
        if failed:
            reasons.append(f"unqualified: {failed}")
        if observed and observed not in ("passed",):
            reasons.append(f"observed_status={observed}")
        if not observed and not quals:
            return "partial", ["no qualification evidence supplied"]
        return ("passed" if (observed == "passed" and not failed) else
                ("partial" if not reasons else "blocked")), reasons

    raise EvidenceError("UNKNOWN_STAGE", f"stage {stage!r} not in {sorted(STAGE_SPEC)}")


def check_caller_did_not_assert(evidence: dict, computed: str) -> None:
    """If the caller supplied a `claimed_status` that is more favorable than the computed
    verdict, reject — callers may not upgrade a verdict to PASS."""
    claimed = evidence.get("claimed_status")
    if claimed is None:
        return
    rank = {"not_run": 0, "tool_error": 0, "blocked": 1, "failed": 1, "partial": 2,
            "stale": 1, "cancelled": 1, "unknown": 0, "passed": 3}
    if rank.get(claimed, 0) > rank.get(computed, 0):
        raise EvidenceError("CALLER_ASSERTED_VERDICT",
                            f"caller claimed_status={claimed} but computed={computed}; "
                            f"callers may not assert a more favorable verdict")


def build_report(stage: str, evidence: dict, run_root: Path, candidate: dict,
                 profile: dict | None, extra_roots: list[Path]) -> dict:
    artifact_type, _dir = STAGE_SPEC[stage]

    # 1. Freshness: candidate identity in the evidence must match the sealed manifest.
    ev_cand = evidence.get("candidate", {}) or {}
    ev_rtl = ev_cand.get("rtl_candidate_id")
    if ev_rtl is not None and ev_rtl != candidate["rtl_candidate_id"]:
        raise EvidenceError("CANDIDATE_MISMATCH",
                            f"evidence rtl_candidate_id={ev_rtl} != sealed {candidate['rtl_candidate_id']}")
    ev_digest = ev_cand.get("candidate_digest") or ev_cand.get("source_manifest_sha256")
    if ev_digest is not None and candidate.get("candidate_digest") and ev_digest != candidate["candidate_digest"] \
       and ev_digest != candidate.get("source_manifest_sha256"):
        raise EvidenceError("CANDIDATE_MISMATCH",
                            f"evidence digest {str(ev_digest)[:12]} != sealed {str(candidate['candidate_digest'])[:12]}")

    # 2. Evidence-hash + path-escape verification for all declared artifacts.
    roots = [run_root] + extra_roots
    verify_evidence_hashes(evidence.get("inputs", []), roots, "input")
    verify_evidence_hashes(evidence.get("outputs", []), roots, "output")

    # 3. Compute the verdict from binding checks (NOT from the caller).
    status, reasons = compute_verdict(stage, evidence, profile)
    check_caller_did_not_assert(evidence, status)

    # 4. Assemble the envelope. No wall-clock — timestamps carried from evidence for idempotence.
    report = {
        "schema_version": evidence.get("schema_version", "1.0"),
        "artifact_type": artifact_type,
        "design_name": evidence["design_name"],
        "flow_id": evidence["flow_id"],
        "run_tag": evidence.get("run_tag"),
        "stage": stage,
        "status": status,
        "evidence_grade": evidence.get("evidence_grade", "tool-executed"),
        "candidate": {
            "verif_candidate_id": ev_cand.get("verif_candidate_id"),
            "rtl_candidate_id": candidate["rtl_candidate_id"],
            "candidate_build_id": ev_cand.get("candidate_build_id"),
            "source_manifest_sha256": candidate.get("source_manifest_sha256") or ev_cand.get("source_manifest_sha256"),
            "testbench_revision": ev_cand.get("testbench_revision"),
        },
        "engine": evidence.get("engine", {"requested": "deterministic", "actual": "deterministic"}),
        "provenance": evidence.get("provenance", {}),
        "inputs": evidence.get("inputs", []),
        "outputs": evidence.get("outputs", []),
        "metrics": evidence.get("metrics", {}),
        "attempt": evidence.get("attempt", {"stage_attempt": 1, "verif_iteration": 1}),
        "harness": {
            "change_id": HARNESS_CHANGE_ID,
            "version": HARNESS_VERSION,
            "producer": "assemble_verification_stage_report.py",
        },
        "verdict_reasons": reasons,
    }
    if "failure" in evidence:
        report["failure"] = evidence["failure"]
    if "change_request" in evidence:
        report["change_request"] = evidence["change_request"]
    if "lesson_candidates" in evidence:
        report["lesson_candidates"] = evidence["lesson_candidates"]
    if "run_manifest" in evidence:
        report["run_manifest"] = evidence["run_manifest"]

    # 5. Schema-validate BEFORE writing (fail-closed).
    import jsonschema
    schema = load_stage_schema(artifact_type)
    try:
        jsonschema.Draft7Validator(schema).validate(report)
    except jsonschema.ValidationError as e:
        raise EvidenceError("SCHEMA_INVALID",
                            f"assembled {artifact_type} fails schema @ {list(e.path)}: {e.message}") from e
    return report


def atomic_write(path: Path, report: dict) -> str:
    """Canonical JSON (sorted keys) + atomic replace. Returns the output sha256."""
    payload = json.dumps(report, indent=2, ensure_ascii=False, sort_keys=True) + "\n"
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".tmp_stage_", suffix=".json")
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(payload)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)
    return hashlib.sha256(payload.encode()).hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser(description="Deterministic verification stage-report emitter.")
    ap.add_argument("--stage", required=True, choices=sorted(STAGE_SPEC))
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--evidence", help="single structured evidence JSON file")
    g.add_argument("--evidence-list", help="newline-delimited list-file of one evidence JSON path")
    ap.add_argument("--run-root", required=True, help="runs/<run_tag>/ directory")
    ap.add_argument("--candidate-manifest", required=True, help="sealed RTL candidate manifest.json")
    ap.add_argument("--profile", default=None, help="verification profile JSON (thresholds authority)")
    ap.add_argument("--candidate-root", default=None,
                    help="candidate src root; extra allowed root for evidence paths")
    ap.add_argument("--out", required=True, help="output verif_<stage>_report.json path")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    try:
        if args.evidence_list:
            lst = [ln.strip() for ln in Path(args.evidence_list).read_text().splitlines() if ln.strip()]
            if len(lst) != 1:
                raise EvidenceError("EVIDENCE_LIST_ARITY",
                                    f"--evidence-list must name exactly 1 evidence file, got {len(lst)}")
            evidence_path = Path(lst[0])
        else:
            evidence_path = Path(args.evidence)

        run_root = Path(args.run_root).resolve()
        out_path = Path(args.out)
        # out must land inside the run-root (no escape).
        _resolve_inside(str(out_path if out_path.is_absolute() else run_root / out_path),
                        [run_root])

        evidence = load_json(evidence_path)
        candidate = load_candidate_binding(Path(args.candidate_manifest))
        profile = load_json(Path(args.profile)) if args.profile else None
        extra_roots = [Path(args.candidate_root).resolve()] if args.candidate_root else []

        report = build_report(args.stage, evidence, run_root, candidate, profile, extra_roots)
        out_sha = atomic_write(out_path, report)
    except EvidenceError as e:
        print(json.dumps({"ok": False, "code": e.code, "error": e.detail}), file=sys.stderr)
        return 2
    except KeyError as e:
        print(json.dumps({"ok": False, "code": "EVIDENCE_FIELD_MISSING",
                          "error": f"required evidence field {e} missing"}), file=sys.stderr)
        return 2

    result = {"ok": True, "stage": args.stage, "status": report["status"],
              "artifact_type": report["artifact_type"], "out": str(out_path),
              "out_sha256": out_sha, "verdict_reasons": report["verdict_reasons"]}
    print(json.dumps(result, indent=2 if args.pretty else None))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())



