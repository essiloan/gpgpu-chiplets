#!/home/s8/Babel/.venv/bin/python
"""RTL spine release-recovery fixtures (regression guard for the accepted_rtl_candidate_id
snapshot bug fixed 2026-07-17).

Proves:
  RECORD-RELEASE  rtl_state.record-release sets accepted_rtl_candidate_id + emits a
                  CANDIDATE_PROMOTED event carrying the id; snapshot stays schema-valid.
  REBUILD-ID      rebuild_state_snapshot recovers the accepted id from the promotion event.
  REBUILD-FALLBACK a CANDIDATE_PROMOTED emitted WITHOUT an id still recovers the right
                  accepted id from the last candidate id seen in the journal (the exact
                  failure mode that left the snapshot stale at RTL-C-0009).
  NO-REGRESS-HANDOFF a late/repair CANDIDATE_PROMOTED does not downgrade HANDED_OFF.

Run: $BB_CAD_PYTHON .claude/tests/test_rtl_release_recovery.py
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


def _validates(rec: dict, schema_name: str) -> bool:
    import jsonschema
    try:
        jsonschema.Draft7Validator(json.loads((SCHEMAS / schema_name).read_text())).validate(rec)
        return True
    except jsonschema.ValidationError:
        return False


def _append(ep: Path, flow: str, event: str, **kw) -> None:
    args = ["--events", str(ep), "--flow-id", flow, "append", "--event", event]
    for k, v in kw.items():
        if v is not None:
            args += [f"--{k.replace('_', '-')}", str(v)]
    _run("rtl_event_journal.py", *args)


def _rebuild(ep: Path) -> dict:
    rc, out, _ = _run("rtl_event_journal.py", "--events", str(ep), "verify", "--rebuild")
    return json.loads(out) if rc == 0 else {}


def test_record_release(root: Path, design: str) -> None:
    sp = root / "designs" / design / "rtl" / "rtl_flow_state.json"
    _run("rtl_state.py", "--root", str(root), "--design", design, "init")
    rc, out, _ = _run("rtl_state.py", "--root", str(root), "--design", design,
                      "record-release", "--rtl-candidate-id", "RTL-C-9001")
    st = json.loads(sp.read_text())
    _check("record_release.sets_accepted",
           rc == 0 and json.loads(out).get("valid") is True
           and st.get("accepted_rtl_candidate_id") == "RTL-C-9001"
           and st.get("status") == "RELEASED")
    _check("record_release.schema_valid", _validates(st, "rtl_flow_state.schema.json"))
    snap = _rebuild(root / "designs" / design / "rtl" / "events.jsonl")
    _check("record_release.id_recovered_from_journal",
           snap.get("accepted_rtl_candidate_id") == "RTL-C-9001")


def test_rebuild_fallback(root: Path, design: str) -> None:
    """The original bug: CANDIDATE_PROMOTED emitted WITHOUT an id left accepted stale.
    Now the last candidate id seen anywhere in the journal is recovered."""
    ep = root / "designs" / design / "rtl" / "events_fb.jsonl"
    flow = f"RTL-{design}-fb"
    ep.write_text("")
    _append(ep, flow, "CONTRACT_FROZEN", stage="contract")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-7777")
    # promotion emitted WITHOUT --rtl-candidate-id (the bare-CLI caller bug)
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release")
    snap = _rebuild(ep)
    _check("rebuild.fallback_recovers_last_seen_id",
           snap.get("accepted_rtl_candidate_id") == "RTL-C-7777"
           and snap.get("status") == "RELEASED",
           f"got {snap.get('accepted_rtl_candidate_id')}/{snap.get('status')}")


def test_no_regress_handoff(root: Path, design: str) -> None:
    """A late/repair CANDIDATE_PROMOTED after HANDOFF_WRITTEN must not downgrade HANDED_OFF."""
    ep = root / "designs" / design / "rtl" / "events_ho.jsonl"
    flow = f"RTL-{design}-ho"
    ep.write_text("")
    _append(ep, flow, "CANDIDATE_INTEGRATED", stage="integration", rtl_candidate_id="RTL-C-8888")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-8888")
    _append(ep, flow, "HANDOFF_WRITTEN", stage="release", rtl_candidate_id="RTL-C-8888")
    _append(ep, flow, "CANDIDATE_PROMOTED", stage="release", rtl_candidate_id="RTL-C-8888")  # repair
    snap = _rebuild(ep)
    _check("rebuild.late_promotion_keeps_handed_off",
           snap.get("status") == "HANDED_OFF"
           and snap.get("accepted_rtl_candidate_id") == "RTL-C-8888",
           f"got {snap.get('status')}")


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        design = "rtl_rel_fixture"
        print("RTL release-recovery fixtures")
        test_record_release(root, design)
        test_rebuild_fallback(root, design)
        test_no_regress_handoff(root, design)

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} rtl release-recovery guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
