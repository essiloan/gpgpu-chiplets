#!/home/s8/Babel/.venv/bin/python
"""HV-MIRROR-01 regression suite — RTL flow-state mirror atomicity + typed tool-result
semantics.

Covers the two harness gaps RTLDEF-VER-010 (stale flow-state mirror) and RTLDEF-VER-009
(runner-success != tool-pass != stage-pass). Positive + negative fixtures for:

  MIRROR
    M1  record-release overwrites a STALE active_rtl_candidate_id (not only-when-None)
    M2  record-release re-points the release-stage rtl_candidate_id mirror
    M3  resync-from-journal repairs a stale snapshot to the journal truth
    M4  resync is IDEMPOTENT (second run makes no change)
    M5  resync fails closed on a TAMPERED / reordered / duplicate journal (never overwrites)
    M6  missing candidate id: rebuild recovers last-seen id; truly-absent -> None (no fabrication)
    M7  rebuild sets per-stage rtl_candidate_id + a non-zero design_iteration_count

  TYPED TOOL-RESULT SEMANTICS
    T1  rc == expect_rc, status pass         -> tool_verdict_ok true,  lint_clean true
    T2  rc != expect_rc, status hand-set pass-> tool_verdict_ok FALSE, lint_clean FALSE (VER-009)
    T3  declared_typed_status unknown        -> tool_verdict_ok FALSE
    T4  rc mismatch + BARE self-waiver       -> NOT discharged (still FALSE)
    T5  rc mismatch + external ledger waiver  -> discharged (true)
    T6  gate re-asserts: tool_verdict_ok=false in artifact -> bb-gate rtl FAIL (no false PASS)
    T7  legacy artifact w/o the field         -> gate default-passes (byte-compat)

Run: $BB_CAD_PYTHON .claude/tests/test_rtl_mirror_typed_semantics.py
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
GATE = ROOT / ".claude" / "skills" / "_gate_common" / "gate_runner.py"

sys.path.insert(0, str(SCRIPTS))
import assemble_rtl_report as A  # noqa: E402

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _run(script: Path, *args: str):
    proc = subprocess.run([PY, str(script), *args], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr


def _append(ep: Path, flow: str, event: str, **kw) -> None:
    args = ["--events", str(ep), "--flow-id", flow, "append", "--event", event]
    for k, v in kw.items():
        if v is not None:
            args += [f"--{k.replace('_', '-')}", str(v)]
    _run(SCRIPTS / "rtl_event_journal.py", *args)


def _rebuild(ep: Path) -> dict:
    rc, out, _ = _run(SCRIPTS / "rtl_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    return json.loads(out) if rc == 0 else {}


# ── MIRROR fixtures ──────────────────────────────────────────────────────

def test_mirror_atomic(root: Path) -> None:
    design = "mir_atomic"
    sp = root / "designs" / design / "rtl" / "rtl_flow_state.json"
    _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design, "init")
    # Simulate the RTLDEF-VER-010 shape: a stale active id survives from a prior round.
    st = json.loads(sp.read_text())
    st["active_rtl_candidate_id"] = "RTL-C-0013-pending"
    st["stages"]["release"] = {"status": "passed", "rtl_candidate_id": "RTL-C-0012"}
    sp.write_text(json.dumps(st))
    rc, out, _ = _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design,
                      "record-release", "--rtl-candidate-id", "RTL-C-9027")
    st = json.loads(sp.read_text())
    _check("M1.record_release_overwrites_stale_active",
           st.get("active_rtl_candidate_id") == "RTL-C-9027"
           and st.get("accepted_rtl_candidate_id") == "RTL-C-9027",
           f"active={st.get('active_rtl_candidate_id')}")
    _check("M2.record_release_repoints_release_stage_mirror",
           st.get("stages", {}).get("release", {}).get("rtl_candidate_id") == "RTL-C-9027")


def test_resync_repairs_and_idempotent(root: Path) -> None:
    design = "mir_resync"
    sp = root / "designs" / design / "rtl" / "rtl_flow_state.json"
    ep = root / "designs" / design / "rtl" / "events.jsonl"
    flow = f"RTL-{design}"
    _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design, "init")
    # Build a durable journal that promotes RTL-C-0027 across several integrations.
    _append(ep, flow, "CONTRACT_FROZEN", stage="contract")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0025")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0026")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "STATIC_COMPLETED", stage="static", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "REVIEW_COMPLETED", stage="review", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "RELEASE_VALIDATED", stage="release", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-0027")
    # Corrupt the mutable mirror by hand (simulating the desync we must repair).
    st = json.loads(sp.read_text())
    st["event_journal"] = str(ep)
    st["active_rtl_candidate_id"] = "RTL-C-0013-pending"
    st["accepted_rtl_candidate_id"] = "RTL-C-0027"
    st["stages"]["static"] = {"status": "stale", "rtl_candidate_id": "RTL-C-0026"}
    sp.write_text(json.dumps(st))

    rc, out, _ = _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design,
                      "resync-from-journal")
    res = json.loads(out) if rc == 0 else {}
    st = json.loads(sp.read_text())
    _check("M3.resync_repairs_stale_active",
           res.get("valid") is True
           and st.get("active_rtl_candidate_id") == "RTL-C-0027"
           and st.get("stages", {}).get("static", {}).get("rtl_candidate_id") == "RTL-C-0027",
           f"active={st.get('active_rtl_candidate_id')} changed={res.get('changed')}")
    # Idempotence: a second resync must report NO change.
    rc2, out2, _ = _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design,
                        "resync-from-journal")
    res2 = json.loads(out2) if rc2 == 0 else {}
    _check("M4.resync_is_idempotent",
           res2.get("valid") is True and res2.get("changed") == {},
           f"second-run changed={res2.get('changed')}")


def test_resync_fail_closed_on_tampered_journal(root: Path) -> None:
    """A reordered/duplicate/tampered journal breaks the hash chain; resync must refuse to
    overwrite the snapshot from a bad journal (never silently rebuild from tampered history)."""
    design = "mir_tamper"
    sp = root / "designs" / design / "rtl" / "rtl_flow_state.json"
    ep = root / "designs" / design / "rtl" / "events.jsonl"
    flow = f"RTL-{design}"
    _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design, "init")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-0027")
    # Tamper: duplicate the last line (breaks seq monotonicity + prev_hash chain).
    lines = ep.read_text().splitlines()
    ep.write_text("\n".join(lines + [lines[-1]]) + "\n")
    # snapshot has a known-good active we must NOT lose to a bad-journal overwrite
    st = json.loads(sp.read_text()); st["event_journal"] = str(ep)
    st["active_rtl_candidate_id"] = "RTL-C-0027"; sp.write_text(json.dumps(st))
    rc, out, _ = _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design,
                      "resync-from-journal")
    res = json.loads(out) if out.strip().startswith("{") else {}
    st_after = json.loads(sp.read_text())
    _check("M5.resync_fails_closed_on_tampered_journal",
           rc == 1 and res.get("valid") is False
           and st_after.get("active_rtl_candidate_id") == "RTL-C-0027",
           f"rc={rc} res={res}")


def test_missing_candidate_id(root: Path) -> None:
    design = "mir_missing"
    ep = root / "designs" / design / "rtl" / "events_a.jsonl"
    flow = f"RTL-{design}-a"
    ep.parent.mkdir(parents=True, exist_ok=True)
    ep.write_text("")
    # promotion emitted WITHOUT an id, but a prior integration carried one -> recover it
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0031")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release")
    snap = _rebuild(ep)
    _check("M6a.recovers_last_seen_id",
           snap.get("accepted_rtl_candidate_id") == "RTL-C-0031"
           and snap.get("active_rtl_candidate_id") == "RTL-C-0031")
    # a journal with NO candidate id anywhere must NOT fabricate one
    ep2 = root / "designs" / design / "rtl" / "events_b.jsonl"
    flow2 = f"RTL-{design}-b"
    ep2.write_text("")
    _append(ep2, flow2, "CONTRACT_FROZEN", stage="contract")
    _append(ep2, flow2, "CANDIDATE_PROMOTED", stage="release")
    snap2 = _rebuild(ep2)
    _check("M6b.no_id_no_fabrication",
           snap2.get("accepted_rtl_candidate_id") is None,
           f"got {snap2.get('accepted_rtl_candidate_id')}")


def test_rebuild_stage_mirror_and_iteration(root: Path) -> None:
    design = "mir_iter"
    ep = root / "designs" / design / "rtl" / "events.jsonl"
    flow = f"RTL-{design}"
    ep.parent.mkdir(parents=True, exist_ok=True)
    ep.write_text("")
    for cid in ("RTL-C-0001", "RTL-C-0002", "RTL-C-0003"):
        _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id=cid)
    _append(ep, flow, "STATIC_COMPLETED", stage="static", rtl_candidate_id="RTL-C-0003")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-0003")
    snap = _rebuild(ep)
    _check("M7a.stage_mirror_set",
           snap.get("stages", {}).get("static", {}).get("rtl_candidate_id") == "RTL-C-0003"
           and snap.get("stages", {}).get("release", {}).get("rtl_candidate_id") == "RTL-C-0003")
    # 3 integrations -> design_iteration_count = max(0, 3-1) = 2 (no bumps, no routes)
    _check("M7b.design_iteration_count_nonzero",
           snap.get("design_iteration_count") == 2,
           f"got {snap.get('design_iteration_count')}")


def test_promotion_advances_active_over_stale(root: Path) -> None:
    """A promotion whose id differs from the last CANDIDATE_INTEGRATED (a late/repair promotion)
    must advance active to the PROMOTED id — not leave it at the last-integrated one. This is
    the exact desync the advance-on-promotion logic repairs; without it active stays stale."""
    design = "mir_advance"
    ep = root / "designs" / design / "rtl" / "events.jsonl"
    flow = f"RTL-{design}"
    ep.parent.mkdir(parents=True, exist_ok=True)
    ep.write_text("")
    # last integration is C-0040, but the promotion pins a DIFFERENT id C-0041 (repair promote)
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0040")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-0041")
    snap = _rebuild(ep)
    _check("M8.promotion_advances_active_to_promoted_id",
           snap.get("active_rtl_candidate_id") == "RTL-C-0041"
           and snap.get("accepted_rtl_candidate_id") == "RTL-C-0041",
           f"active={snap.get('active_rtl_candidate_id')}")


def test_resync_preserves_coordinator_iteration_count(root: Path) -> None:
    """design_iteration_count is coordinator-owned (bump-iteration), NOT derivable from the RTL
    journal (no DESIGN_ITERATION_BUMPED events today). resync must PRESERVE it, never clobber it
    with the FINDING_ROUTED proxy — otherwise it would create the exact desync it exists to fix
    (live gpgpu_chiplets: manifest/coordinator=7 vs journal proxy=18)."""
    design = "mir_itercount"
    sp = root / "designs" / design / "rtl" / "rtl_flow_state.json"
    ep = root / "designs" / design / "rtl" / "events.jsonl"
    flow = f"RTL-{design}"
    _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design, "init")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "FINDING_ROUTED", stage="release", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "FINDING_ROUTED", stage="release", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "FINDING_ROUTED", stage="release", rtl_candidate_id="RTL-C-0027")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-0027")
    st = json.loads(sp.read_text())
    st["event_journal"] = str(ep)
    st["design_iteration_count"] = 7  # coordinator-owned truth
    st["active_rtl_candidate_id"] = "RTL-C-0013-pending"  # stale — SHOULD be repaired
    sp.write_text(json.dumps(st))
    rc, out, _ = _run(SCRIPTS / "rtl_state.py", "--root", str(root), "--design", design,
                      "resync-from-journal")
    st = json.loads(sp.read_text())
    _check("M9.resync_preserves_coordinator_iteration_count",
           st.get("design_iteration_count") == 7                       # NOT clobbered to proxy 3
           and st.get("active_rtl_candidate_id") == "RTL-C-0027",      # stale still repaired
           f"iter={st.get('design_iteration_count')} active={st.get('active_rtl_candidate_id')}")


# ── TYPED TOOL-RESULT SEMANTICS fixtures ───────────────────────────────────

def _static_report(tool_evidence: list[dict]) -> dict:
    return {
        "artifact_type": "rtl_static_report", "status": "pass",
        "static_status": {"compile_elab": "pass", "superlint": "not_run", "blocking_findings": 0},
        "tool_evidence": tool_evidence,
    }


def _reports(tool_evidence: list[dict]) -> dict:
    return {
        "static": _static_report(tool_evidence),
        "review": {"status": "pass", "review_status": {"blocking_findings": 0}, "findings": []},
        "integration": {"status": "pass"}, "contract": {"status": "pass"},
        "implementation": {"status": "pass"},
    }


PROFILE = {"superlint": "disabled"}


def test_tool_verdict_semantics() -> None:
    # T1 clean pass
    ok, tr = A.tool_verdict_ok(_static_report([
        {"tool": "slang", "exit_code": 0, "expect_rc": 0, "status": "pass"}]))
    lc, _ = A.derive_lint_clean(_reports([
        {"tool": "slang", "exit_code": 0, "expect_rc": 0, "status": "pass"}]), PROFILE)
    _check("T1.clean_pass", ok is True and lc is True)

    # T2 rc mismatch, status hand-set pass (the RTLDEF-VER-009 shape: rc=5, expect_rc=0)
    vev = [{"tool": "slang", "exit_code": 5, "expect_rc": 0, "status": "pass",
            "declared_typed_status": "unknown", "waived": 20}]
    ok2, tr2 = A.tool_verdict_ok(_static_report(vev))
    lc2, lct2 = A.derive_lint_clean(_reports(vev), PROFILE)
    _check("T2.rc_mismatch_hand_pass_blocks",
           ok2 is False and lc2 is False and lct2["tool_verdict_ok"] is False,
           f"ok={ok2} lint_clean={lc2}")

    # T3 declared unknown, rc ok -> still a verdict fail
    ok3, _ = A.tool_verdict_ok(_static_report([
        {"tool": "slang", "exit_code": 0, "expect_rc": 0, "status": "pass",
         "declared_typed_status": "unknown"}]))
    _check("T3.declared_unknown_blocks", ok3 is False)

    # T4 rc mismatch + BARE self-waiver -> NOT discharged
    ok4, _ = A.tool_verdict_ok(_static_report([
        {"tool": "slang", "exit_code": 5, "expect_rc": 0, "status": "pass",
         "waiver": {"authorized": True}}]))
    _check("T4.bare_self_waiver_not_discharged", ok4 is False)

    # T5 rc mismatch + EXTERNAL ledger waiver -> discharged
    ok5, _ = A.tool_verdict_ok(_static_report([
        {"tool": "slang", "exit_code": 5, "expect_rc": 0, "status": "pass",
         "waiver": {"authorized": True, "waiver_id": "RTL-WVR-0007",
                    "approver": "release-owner", "expires_at": "2026-12-31",
                    "scope": {"candidate_id": "RTL-C-0027"}}}]))
    _check("T5.external_ledger_waiver_discharges", ok5 is True)


def test_gate_reasserts(root: Path) -> None:
    # T6 artifact with tool_verdict_ok=false -> gate FAIL
    art_bad = {
        "design_name": "d", "top_module": "t", "modules": [{"name": "t", "file": "t.sv"}],
        "file_list": "f.f", "lint_clean": False,
        "static_status": {"compile_elab": "pass", "superlint": "not_run",
                          "blocking_findings": 0, "tool_verdict_ok": False},
        "lessons": [{"path": "wiki/lessons/rtl/x.md"}],
    }
    p = root / "art_bad.json"; p.write_text(json.dumps(art_bad))
    rc, out, _ = _run(GATE, "rtl", str(p))
    res = json.loads(out) if out.strip().startswith("{") else {}
    _check("T6.gate_fails_on_tool_verdict_false",
           rc == 1 and res.get("pass") is False
           and res.get("checks", {}).get("tool_verdict_ok", {}).get("pass") is False,
           f"rc={rc} pass={res.get('pass')}")

    # T7 legacy artifact WITHOUT the field -> gate default-passes that check
    art_legacy = {
        "design_name": "d", "top_module": "t", "modules": [{"name": "t", "file": "t.sv"}],
        "file_list": "f.f", "lint_clean": True,
        "static_status": {"compile_elab": "pass", "superlint": "pass", "blocking_findings": 0},
        "lessons": [{"path": "wiki/lessons/rtl/x.md"}],
    }
    p2 = root / "art_legacy.json"; p2.write_text(json.dumps(art_legacy))
    rc2, out2, _ = _run(GATE, "rtl", str(p2))
    res2 = json.loads(out2) if out2.strip().startswith("{") else {}
    _check("T7.legacy_artifact_default_passes",
           rc2 == 0 and res2.get("pass") is True
           and res2.get("checks", {}).get("tool_verdict_ok", {}).get("pass") is True,
           f"rc={rc2} pass={res2.get('pass')}")


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        print("HV-MIRROR-01 mirror + typed-tool-result fixtures")
        test_mirror_atomic(root)
        test_resync_repairs_and_idempotent(root)
        test_resync_fail_closed_on_tampered_journal(root)
        test_missing_candidate_id(root)
        test_rebuild_stage_mirror_and_iteration(root)
        test_promotion_advances_active_over_stale(root)
        test_resync_preserves_coordinator_iteration_count(root)
        test_tool_verdict_semantics()
        test_gate_reasserts(root)

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} HV-MIRROR-01 guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
