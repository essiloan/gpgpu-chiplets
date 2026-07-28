#!/home/s8/Babel/.venv/bin/python
"""ARCH-H1 spine functional + negative fixtures (plan §15 Phase 2 DoD, §26.5).

Proves the ARCH-H1 deterministic spine actually enforces its invariants — a guard that
cannot fail is worthless (plan §26.5: "negative mutation did not trigger the expected
failure" is a stop-the-line condition). Exercises, on a throwaway temp design tree:

  STATE     init → FSM legal/illegal transition → tool-retry vs design-iteration split →
            invalidate marks evaluators stale → atomic file exists + schema-valid.
  JOURNAL   append chains seq+prev_hash → verify() passes → TAMPER a line → verify() raises.
  CANDIDATE seal is content-addressed + immutable → verify-integrity ok → mutate a sealed
            byte → verify-integrity = CANDIDATE_TAMPERED.
  AUTHORITY build registry → duplicate fact_class = REGISTRY_DUPLICATE_AUTHORITY (fail-closed)
            → drift check fires when an authority source changes.
  WORKGRAPH build DAG → cycle = DEPENDENCY_CYCLE → write-scope overlap in one concurrency
            group = WRITE_SCOPE_CONFLICT → two owners of one authority = AUTHORITY_OWNERSHIP_CONFLICT
            → frontier respects depends_on.
  RECOVERY  rebuild_state_snapshot from the journal reconstructs the stage view.

Run: $BB_CAD_PYTHON .claude/tests/test_arch_h1_spine.py
Exit 0 = all guards fire as expected; non-zero = a guard regressed.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = os.environ.get("BB_CAD_PYTHON", sys.executable)
SCRIPTS = ROOT / ".claude" / "scripts"
SCHEMAS = ROOT / ".claude" / "schemas"

_results = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _run(script: str, *args: str):
    proc = subprocess.run([PY, str(SCRIPTS / script), *args], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr


def _schema(name: str) -> dict:
    return json.loads((SCHEMAS / name).read_text())


def _validates(rec: dict, schema_name: str) -> bool:
    import jsonschema
    try:
        jsonschema.Draft7Validator(_schema(schema_name)).validate(rec)
        return True
    except jsonschema.ValidationError:
        return False


def test_state(root: Path, design: str) -> None:
    rc, out, _ = _run("architecture_state.py", "--root", str(root), "--design", design, "init")
    _check("state.init_ok", rc == 0 and json.loads(out).get("valid") is True)
    sp = root / "designs" / design / "architecture" / "architecture_flow_state.json"
    _check("state.file_exists", sp.is_file())
    _check("state.schema_valid", _validates(json.loads(sp.read_text()), "architecture_flow_state.schema.json"))

    # legal transition contract pending->passed
    rc, out, _ = _run("architecture_state.py", "--root", str(root), "--design", design,
                      "set-stage", "--stage", "contract", "--status", "passed")
    _check("state.legal_transition", rc == 0 and json.loads(out).get("valid") is True)

    # illegal transition contract passed->failed (not in the passed transition set)
    rc, out, _ = _run("architecture_state.py", "--root", str(root), "--design", design,
                      "set-stage", "--stage", "contract", "--status", "failed")
    _check("state.illegal_transition_blocked", rc == 1 and json.loads(out).get("valid") is False,
           f"expected fail, got rc={rc}")

    # tool-retry does NOT bump design iteration
    _run("architecture_state.py", "--root", str(root), "--design", design,
         "record-tool-retry", "--stage", "contract")
    st = json.loads(sp.read_text())
    _check("state.tool_retry_isolated",
           st["tool_retries"]["contract"] == 1 and st["design_iteration_count"] == 0)

    # mark static passed, then invalidate on authority change → static goes stale
    _run("architecture_state.py", "--root", str(root), "--design", design,
         "set-stage", "--stage", "static", "--status", "passed")
    _run("architecture_state.py", "--root", str(root), "--design", design,
         "invalidate", "--changed-input", "authority_registry", "--reason", "auth changed")
    st = json.loads(sp.read_text())
    _check("state.invalidate_marks_stale", st["stages"]["static"]["status"] == "stale")

    # change-impact record validates + is package-aware (no packages yet → empty)
    rc, out, _ = _run("architecture_state.py", "--root", str(root), "--design", design,
                      "change-impact", "--changed-input", "module_contract")
    ci = json.loads(out)
    _check("state.change_impact_valid", rc == 0 and _validates(
        {k: v for k, v in ci.items() if not k.startswith("_")}, "architecture_change_impact.schema.json"))
    _check("state.change_impact_conservative_unknown",
           "module" in ci.get("invalidated_stages", []))


def test_journal(root: Path, design: str) -> None:
    ep = root / "designs" / design / "architecture" / "events.jsonl"
    fid = f"ARCH-{design}"
    for ev in ("RUN_CREATED", "IDEA_CONTRACT_FROZEN", "CANDIDATE_INTEGRATED"):
        _run("architecture_event_journal.py", "--events", str(ep), "--flow-id", fid,
             "append", "--event", ev)
    rc, out, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify")
    _check("journal.chain_verifies", rc == 0 and json.loads(out).get("valid") is True)
    _check("journal.seq_monotonic", json.loads(out).get("count") == 3)

    # TAMPER: rewrite a middle line's reason and confirm verify() raises (broken prev_hash)
    lines = ep.read_text().splitlines()
    rec = json.loads(lines[1])
    rec["reason"] = "tampered"
    lines[1] = json.dumps(rec, ensure_ascii=False)
    ep.write_text("\n".join(lines) + "\n")
    rc, out, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify")
    _check("journal.tamper_detected", rc == 1 and json.loads(out).get("valid") is False,
           f"expected tamper fail, got rc={rc}")


def test_candidate(root: Path, design: str) -> None:
    cdir = root / "designs" / design / "arch_spec"
    cdir.mkdir(parents=True, exist_ok=True)
    a = cdir / "address_map.yaml"
    a.write_text("regions:\n  - {name: cfg, base: 0x0}\n")
    rc, out, _ = _run("architecture_candidate.py", "--root", str(root), "--design", design,
                      "seal", "--contract", str(a), "--authority-set-id", "auth-abc",
                      "--src-root", str(root))
    man = json.loads(out)
    cid = man.get("architecture_candidate_id")
    _check("candidate.seal_ok", rc == 0 and cid and cid.startswith("ARCH-C"))
    _check("candidate.content_addressed", man.get("candidate_digest", "").startswith("d-"))

    rc, out, _ = _run("architecture_candidate.py", "--root", str(root), "--design", design,
                      "verify-integrity", "--candidate-id", cid)
    _check("candidate.integrity_ok", rc == 0 and json.loads(out).get("immutable") is True)

    # TAMPER a sealed byte (use the manifest's recorded relpath — seal preserves the path
    # relative to --src-root, so it is NOT a bare basename here).
    sealed_rel = man["files"][0]["path"]
    sealed = root / "designs" / design / "architecture" / "candidates" / cid / sealed_rel
    sealed.write_text("regions:\n  - {name: cfg, base: 0xFF}\n")
    rc, out, _ = _run("architecture_candidate.py", "--root", str(root), "--design", design,
                      "verify-integrity", "--candidate-id", cid)
    r = json.loads(out)
    _check("candidate.tamper_detected",
           rc == 1 and r.get("immutable") is False and r.get("reason") == "CANDIDATE_TAMPERED")


def test_authority(root: Path, design: str, tmp: Path) -> None:
    # a real authority source so digest refresh works
    aspec = root / "designs" / design / "arch_spec"
    aspec.mkdir(parents=True, exist_ok=True)
    amap = aspec / "address_map.yaml"
    amap.write_text("regions: []\n")
    rel = str(amap.relative_to(root))

    good = [
        {"fact_class": "address_map", "authority_path": rel, "authority_kind": "yaml",
         "evidence_class": "declared", "owner_package_id": "WP-ADDR"},
        {"fact_class": "fault_codes", "authority_path": rel, "authority_kind": "yaml",
         "evidence_class": "declared", "owner_package_id": "WP-RAS"},
    ]
    ge = tmp / "good_entries.json"
    ge.write_text(json.dumps(good))
    rc, out, _ = _run("architecture_authority.py", "--root", str(root), "--design", design,
                      "build", "--entries-json", str(ge))
    info = json.loads(out)
    _check("authority.build_ok", rc == 0 and info.get("valid") is True
           and info.get("authority_set_id", "").startswith("auth-"))

    # DUPLICATE fact_class → REGISTRY_DUPLICATE_AUTHORITY
    dup = good + [{"fact_class": "address_map", "authority_path": "other.yaml",
                   "authority_kind": "yaml", "evidence_class": "declared",
                   "owner_package_id": "WP-OTHER"}]
    de = tmp / "dup_entries.json"
    de.write_text(json.dumps(dup))
    rc, out, _ = _run("architecture_authority.py", "--root", str(root), "--design", design,
                      "check", "--entries-json", str(de))
    r = json.loads(out)
    _check("authority.duplicate_rejected",
           rc == 1 and any("REGISTRY_DUPLICATE_AUTHORITY" in v for v in r.get("violations", [])))

    # drift: mutate the authority source after build
    amap.write_text("regions: [{name: cfg}]\n")
    rc, out, _ = _run("architecture_authority.py", "--root", str(root), "--design", design,
                      "check-drift")
    r = json.loads(out)
    _check("authority.drift_detected", rc == 1 and r.get("ok") is False and len(r.get("drifted", [])) >= 1)


def test_workgraph(root: Path, design: str, tmp: Path) -> None:
    base = {"design_name": design, "scope": "s", "read_only_deps": [],
            "acceptance_checks": [], "output_schemas": ["architecture_module_contract.schema.json"]}
    # valid 3-package DAG: WP-A -> WP-B -> WP-C
    pkgs = [
        {**base, "package_id": "WP-A", "allowed_write_paths": ["arch_spec/A"], "depends_on": []},
        {**base, "package_id": "WP-B", "allowed_write_paths": ["arch_spec/B"], "depends_on": ["WP-A"]},
        {**base, "package_id": "WP-C", "allowed_write_paths": ["arch_spec/C"], "depends_on": ["WP-B"]},
    ]
    pj = tmp / "pkgs.json"
    pj.write_text(json.dumps(pkgs))
    rc, out, _ = _run("architecture_workgraph.py", "--root", str(root), "--design", design,
                      "build", "--packages-json", str(pj))
    r = json.loads(out)
    _check("workgraph.build_ok", rc == 0 and r.get("valid") is True
           and r.get("topo_order") == ["WP-A", "WP-B", "WP-C"])
    _check("workgraph.frontier_respects_deps", r.get("leasable") == ["WP-A"])

    # CYCLE
    cyc = [
        {**base, "package_id": "WP-X", "allowed_write_paths": ["arch_spec/X"], "depends_on": ["WP-Y"]},
        {**base, "package_id": "WP-Y", "allowed_write_paths": ["arch_spec/Y"], "depends_on": ["WP-X"]},
    ]
    cj = tmp / "cyc.json"
    cj.write_text(json.dumps(cyc))
    rc, out, _ = _run("architecture_workgraph.py", "--root", str(root), "--design", design,
                      "check", "--packages-json", str(cj))
    r = json.loads(out)
    _check("workgraph.cycle_rejected",
           rc == 1 and any("DEPENDENCY_CYCLE" in v for v in r.get("reasons", [])))

    # WRITE_SCOPE_CONFLICT within one concurrency group
    conflict = [
        {**base, "package_id": "WP-P", "allowed_write_paths": ["arch_spec/SHARED"],
         "concurrency_group": "g1", "depends_on": []},
        {**base, "package_id": "WP-Q", "allowed_write_paths": ["arch_spec/SHARED"],
         "concurrency_group": "g1", "depends_on": []},
    ]
    fj = tmp / "conflict.json"
    fj.write_text(json.dumps(conflict))
    rc, out, _ = _run("architecture_workgraph.py", "--root", str(root), "--design", design,
                      "check", "--packages-json", str(fj))
    r = json.loads(out)
    _check("workgraph.write_scope_conflict_rejected",
           rc == 1 and any("WRITE_SCOPE_CONFLICT" in v for v in r.get("reasons", [])))

    # AUTHORITY_OWNERSHIP_CONFLICT: two packages own the same authority key
    authconf = [
        {**base, "package_id": "WP-M", "allowed_write_paths": ["arch_spec/M"],
         "canonical_authority_ownership": ["address_map"], "depends_on": []},
        {**base, "package_id": "WP-N", "allowed_write_paths": ["arch_spec/N"],
         "canonical_authority_ownership": ["address_map"], "depends_on": []},
    ]
    aj = tmp / "authconf.json"
    aj.write_text(json.dumps(authconf))
    rc, out, _ = _run("architecture_workgraph.py", "--root", str(root), "--design", design,
                      "check", "--packages-json", str(aj))
    r = json.loads(out)
    _check("workgraph.authority_ownership_conflict_rejected",
           rc == 1 and any("AUTHORITY_OWNERSHIP_CONFLICT" in v for v in r.get("reasons", [])))


def test_recovery(root: Path, design: str) -> None:
    ep = root / "designs" / design / "architecture" / "events.jsonl"
    # fresh journal for a clean rebuild
    fid = f"ARCH-{design}-rec"
    ep.write_text("")
    for ev, stg in (("IDEA_CONTRACT_FROZEN", "contract"), ("CANDIDATE_INTEGRATED", "integration"),
                    ("STATIC_COMPLETED", "static")):
        _run("architecture_event_journal.py", "--events", str(ep), "--flow-id", fid,
             "append", "--event", ev, "--stage", stg,
             *(["--architecture-candidate-id", "ARCH-C0001"] if ev == "CANDIDATE_INTEGRATED" else []))
    rc, out, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    snap = json.loads(out)
    _check("recovery.rebuild_from_journal",
           rc == 0 and snap["stages"].get("contract", {}).get("status") == "passed"
           and snap["stages"].get("static", {}).get("status") == "passed"
           and snap.get("active_architecture_candidate_id") == "ARCH-C0001")
    # a single integrated candidate = iteration 0 (no re-integration yet)
    _check("recovery.design_iteration_zero_for_first_candidate",
           snap.get("design_iteration_count") == 0)

    # a re-integration (second CANDIDATE_INTEGRATED) reconstructs design_iteration_count == 1,
    # mirroring architecture_state.bump_design_iteration (pins the journal-replay iteration count).
    _run("architecture_event_journal.py", "--events", str(ep), "--flow-id", fid,
         "append", "--event", "CANDIDATE_INTEGRATED", "--stage", "integration",
         "--architecture-candidate-id", "ARCH-C0002")
    rc2, out2, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    snap2 = json.loads(out2)
    _check("recovery.design_iteration_reconstructed_on_reintegration",
           rc2 == 0 and snap2.get("design_iteration_count") == 1
           and snap2.get("active_architecture_candidate_id") == "ARCH-C0002")


def test_release_recovery(root: Path, design: str) -> None:
    """ARCH-H6 defect fix: release identity (accepted_release_id/released_at) is a durable,
    recoverable fact, and design_iteration_count is exact via DESIGN_ITERATION_BUMPED —
    not a hand-injected orphan key and not a lossy re-integration guess."""
    sp = root / "designs" / design / "architecture" / "architecture_flow_state.json"
    ep = root / "designs" / design / "architecture" / "events.jsonl"

    # record-release sets the fields via the sanctioned verb + re-saves schema-valid.
    rc, out, _ = _run("architecture_state.py", "--root", str(root), "--design", design,
                      "record-release", "--release-id", "ARCH-R-9001",
                      "--architecture-candidate-id", "ARCH-C0002")
    ok = rc == 0 and json.loads(out).get("valid") is True
    st = json.loads(sp.read_text())
    _check("release.record_release_sets_fields",
           ok and st.get("accepted_release_id") == "ARCH-R-9001"
           and st.get("released_at") is not None
           and st.get("accepted_architecture_candidate_id") == "ARCH-C0002")
    _check("release.snapshot_still_schema_valid",
           _validates(st, "architecture_flow_state.schema.json"))

    # the durable RELEASE_PROMOTED event was appended and a rebuild recovers the release id.
    rc, out, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    snap = json.loads(out)
    _check("release.release_id_recovered_from_journal",
           rc == 0 and snap.get("accepted_release_id") == "ARCH-R-9001"
           and snap.get("accepted_architecture_candidate_id") == "ARCH-C0002")

    # bump-iteration emits DESIGN_ITERATION_BUMPED so the count is EXACT on rebuild, even
    # though there are 2 CANDIDATE_INTEGRATED events (which the old N-1 proxy would miscount).
    _run("architecture_state.py", "--root", str(root), "--design", design,
         "bump-iteration", "--reason", "design-fix", "--architecture-candidate-id", "ARCH-C0003")
    rc, out, _ = _run("architecture_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    snap = json.loads(out)
    _check("release.iteration_exact_via_durable_event",
           rc == 0 and snap.get("design_iteration_count") == 1)


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        design = "spine_fixture"
        tmp = root / "_tmp"
        tmp.mkdir(parents=True, exist_ok=True)
        print("ARCH-H1 spine fixtures")
        test_state(root, design)
        test_journal(root, design)
        test_candidate(root, design)
        test_authority(root, design, tmp)
        test_workgraph(root, design, tmp)
        test_recovery(root, design)
        test_release_recovery(root, design)

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} spine guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
