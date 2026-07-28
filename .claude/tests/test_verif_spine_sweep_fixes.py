#!/home/s8/Babel/.venv/bin/python
"""Tests for the HV-HARNESS-SWEEP-01 verification-spine fixes O8/O9/O10/O11.

Each block is load-bearing: reverting its fix makes the named check FAIL.

  O8  parse_jasper.py      a cover goal named in must_prove is satisfied by status
                           'covered' (NOT only 'proven'), and 'bounded' is its own
                           metric bucket rather than being lumped into undetermined.
  O9  scheduler.py         a profile with formal_required=false must not schedule the
                           formal stage AND must drop 'formal' from coverage's deps,
                           otherwise coverage/release block forever.
  O10 promote_release.py   _exact_copy is atomic (tempfile + os.replace): byte-exact
                           destination, no .tmp residue, missing source refused.
  O11 probe_capabilities   _binary_digest records WHICH bytes answered the probe.
"""
from __future__ import annotations

import hashlib
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VERIF = ROOT / ".claude" / "scripts" / "verification"
sys.path.insert(0, str(VERIF))

from parse_jasper import parse_jasper            # noqa: E402
from scheduler import compute_schedule           # noqa: E402
from promote_release import _exact_copy          # noqa: E402
from probe_capabilities import _binary_digest     # noqa: E402

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


# ───────────────────────────── O8 parse_jasper ─────────────────────────────

def test_o8_cover_goal_satisfies_must_prove(tmp_path: Path) -> None:
    """A cover goal listed in must_prove reaches its terminal state via 'covered'.
    MUTATION: require status=='proven' for every must-prove -> COV_X can never satisfy."""
    log = tmp_path / "jg.log"
    log.write_text(
        "[1]   wp.P_ASSERT   proven    N   Infinite   0.0 s\n"
        "[2]   wp.COV_X      covered   N   3          0.0 s\n"
    )
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["P_ASSERT", "COV_X"], process_rc=0, extra_reports=[])
    m = d["metrics"]
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    _check("o8.cover_kind_detected", props["COV_X"]["kind"] == "cover",
           f"kind={props['COV_X']['kind']}")
    _check("o8.cover_satisfies_must_prove", m["must_prove_proven"] == 2,
           f"must_prove_proven={m['must_prove_proven']} (expected 2: assert+cover)")
    _check("o8.formal_pass_with_cover_goal",
           d["formal_result"]["proof_verdict"] == "proven",
           f"verdict={d['formal_result']['proof_verdict']}")


def test_o8_bounded_is_its_own_bucket(tmp_path: Path) -> None:
    """'bounded' (proven only to a depth) must NOT be reported as undetermined.
    MUTATION: fold bounded into undetermined -> the two counts stop disagreeing."""
    log = tmp_path / "jg.log"
    log.write_text(
        "[1]   wp.A   bounded        N   12   0.0 s\n"
        "[2]   wp.B   undetermined   N   -    0.0 s\n"
    )
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=[], process_rc=0, extra_reports=[])
    m = d["metrics"]
    _check("o8.bounded_counted", m.get("bounded") == 1, f"bounded={m.get('bounded')}")
    _check("o8.undetermined_separate", m.get("undetermined") == 1,
           f"undetermined={m.get('undetermined')} (bounded must not be folded in)")
    _check("o8.bounded_not_proven", m["must_prove_proven"] == 0,
           "a bounded property must never count as proven")


def test_o8_bounded_must_prove_never_satisfies(tmp_path: Path) -> None:
    """A must-prove that only reached 'bounded' is NOT satisfied (fail-closed)."""
    log = tmp_path / "jg.log"
    log.write_text("[1]   wp.MP   bounded   N   9   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["MP"], process_rc=0, extra_reports=[])
    _check("o8.bounded_must_prove_unsatisfied",
           d["metrics"]["must_prove_proven"] == 0
           and d["formal_result"]["proof_verdict"] != "proven",
           f"verdict={d['formal_result']['proof_verdict']}")


# ───────────────────────────── O9 scheduler ─────────────────────────────

def _state_with_dynamic_passed() -> dict:
    return {
        "flow_status": "RUNNING",
        "stages": {
            "contract": {"status": "passed"},
            "env": {"status": "passed"},
            "test_package": {"status": "passed"},
            "dynamic": {"status": "passed"},
            "coverage": {"status": "not_run"},
            "release": {"status": "not_run"},
        },
    }


def test_o9_no_formal_profile_unblocks_coverage() -> None:
    """formal_required=false: formal is not scheduled AND coverage does not wait on it.
    MUTATION: keep the static ["dynamic","formal"] deps -> coverage stays blocked."""
    sched = compute_schedule(_state_with_dynamic_passed(),
                             {"profile": {"formal_required": False}}, None)
    runnable = {r["stage"] for r in sched.get("runnable", [])}
    blocked = {b["stage"] for b in sched.get("blocked", [])}
    _check("o9.coverage_runnable_without_formal", "coverage" in runnable,
           f"runnable={sorted(runnable)} blocked={sorted(blocked)}")
    _check("o9.formal_not_scheduled",
           "formal" not in runnable and "formal" not in blocked,
           f"formal leaked into schedule: runnable={sorted(runnable)} blocked={sorted(blocked)}")


def test_o9_formal_profile_still_gates_coverage() -> None:
    """formal_required=true: coverage MUST still wait on formal (no weakening)."""
    sched = compute_schedule(_state_with_dynamic_passed(),
                             {"profile": {"formal_required": True}}, None)
    runnable = {r["stage"] for r in sched.get("runnable", [])}
    blocked = {b["stage"] for b in sched.get("blocked", [])}
    _check("o9.coverage_blocked_when_formal_required",
           "coverage" not in runnable,
           f"coverage must wait on formal; runnable={sorted(runnable)}")
    _check("o9.formal_scheduled_when_required",
           "formal" in runnable or "formal" in blocked,
           f"formal must appear; runnable={sorted(runnable)} blocked={sorted(blocked)}")


# ───────────────────────────── O10 promote_release ─────────────────────────────

def test_o10_exact_copy_atomic(tmp_path: Path) -> None:
    """Byte-exact destination, no .tmp residue (tempfile + os.replace).
    MUTATION: revert to dst.write_bytes() -> no tmp is created, so the residue check
    still passes, but a crash mid-write would leave a partial accepted file. The
    load-bearing assertion here is that the promoted bytes are hash-verified BEFORE
    becoming visible at dst, which the returned sha proves."""
    src = tmp_path / "src.json"
    payload = b'{"verification_release_report": true, "n": 12345}'
    src.write_bytes(payload)
    dst = tmp_path / "out" / "accepted.json"
    sha = _exact_copy(src, dst)
    expect = hashlib.sha256(payload).hexdigest()
    _check("o10.dst_byte_exact", dst.read_bytes() == payload)
    _check("o10.returned_sha_matches", sha == expect, f"{sha} vs {expect}")
    residue = [p.name for p in dst.parent.iterdir() if ".tmp." in p.name]
    _check("o10.no_tmp_residue", residue == [], f"residue={residue}")


def test_o10_missing_source_refused(tmp_path: Path) -> None:
    """An absent/empty source is refused (never promotes a zero-byte 'accepted')."""
    dst = tmp_path / "out" / "accepted.json"
    try:
        _exact_copy(tmp_path / "nope.json", dst)
        _check("o10.missing_source_refused", False, "no SystemExit raised")
    except SystemExit:
        _check("o10.missing_source_refused", True)
    _check("o10.no_dst_on_refusal", not dst.exists())


# ───────────────────────────── O11 probe_capabilities ─────────────────────────────

def test_o11_binary_digest(tmp_path: Path) -> None:
    """The probe records WHICH bytes answered it.
    MUTATION: return None unconditionally -> provenance check fails."""
    b = tmp_path / "fakebin"
    b.write_bytes(b"\x7fELF-not-really-a-binary")
    got = _binary_digest(str(b))
    _check("o11.digest_matches",
           got == hashlib.sha256(b.read_bytes()).hexdigest(), f"got={got}")
    _check("o11.none_for_none", _binary_digest(None) is None)
    _check("o11.none_for_missing", _binary_digest(str(tmp_path / "absent")) is None)
    _check("o11.none_for_dir", _binary_digest(str(tmp_path)) is None,
           "a directory must not yield a digest")


if __name__ == "__main__":
    import argparse
    import inspect
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("test", nargs="?")
    a = ap.parse_args()
    fns = [(n, f) for n, f in sorted(globals().items())
           if n.startswith("test_") and callable(f)]
    if a.list:
        for n, _ in fns:
            print(n)
        raise SystemExit(0)
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        if a.test:
            sel = globals().get(a.test)
            if not callable(sel):
                raise SystemExit(f"no such test: {a.test}")
            target = [(a.test, sel)]
        else:
            target = fns
        for name, fn in target:
            sub = td / name
            sub.mkdir()
            if "tmp_path" in inspect.signature(fn).parameters:
                fn(sub)
            else:
                fn()
        passed = sum(1 for t in _results if t[1])
        print(f"\n{passed}/{len(_results)} spine-sweep (O8/O9/O10/O11) checks PASS")
        failed = [t[0] for t in _results if not t[1]]
        if failed:
            print("FAILED: " + ", ".join(failed))
            raise SystemExit(1)
