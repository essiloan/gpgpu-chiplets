#!/home/s8/Babel/.venv/bin/python
"""Mutation-verified test for verification fan-in candidate binding (V-01 / O6).

Asserts the fail-closed contract: once the flow declares an expected candidate_id (or
property_set_id), a job/result with a NULL/absent binding is UNBOUND evidence and is treated as
STALE — not silently accepted. Covers BOTH build_dynamic_fanin and build_formal_fanin.

Mutation check: revert fanin.py:105 to `... and frc is not None and frc != candidate_id` → the
formal null-candidate case below FAILS (the null binding escapes, no longer stale). That proves the
test is non-vacuous.
"""
from __future__ import annotations
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / ".claude" / "scripts" / "verification"
sys.path.insert(0, str(ROOT))
from fanin import build_dynamic_fanin, build_formal_fanin  # noqa: E402

CAND = "RTL-C-0031"
PSID = "PS-abc"
_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def main() -> int:
    # ── DYNAMIC: null candidate_id job is stale when expected candidate is known ──
    dyn_null = build_dynamic_fanin(
        expected_job_ids=["J1"],
        job_results=[{"job_id": "J1", "candidate_id": None, "test_verdict": "pass"}],
        candidate_id=CAND)
    _check("dynamic.null_candidate_is_stale", "J1" in dyn_null["stale"] and not dyn_null["valid"],
           f"stale={dyn_null['stale']} valid={dyn_null['valid']}")

    dyn_match = build_dynamic_fanin(
        expected_job_ids=["J1"],
        job_results=[{"job_id": "J1", "candidate_id": CAND, "test_verdict": "pass"}],
        candidate_id=CAND)
    _check("dynamic.matched_candidate_not_stale", not dyn_match["stale"] and dyn_match["valid"],
           f"stale={dyn_match['stale']} valid={dyn_match['valid']}")

    # ── FORMAL: null candidate_id result is stale when expected candidate is known (O6 fix) ──
    form_null_cand = build_formal_fanin(
        expected_partitions=["FIREWALL"],
        must_prove_ids=[],
        formal_results=[{"partition_id": "FIREWALL", "property_set_id": PSID,
                         "candidate_id": None, "properties": []}],
        candidate_id=CAND, property_set_id=PSID)
    _check("formal.null_candidate_is_stale_O6", "FIREWALL" in form_null_cand["stale"]
           and not form_null_cand["valid"],
           f"stale={form_null_cand['stale']} valid={form_null_cand['valid']}")

    # ── FORMAL: null property_set_id result is stale when expected property_set known ──
    form_null_psid = build_formal_fanin(
        expected_partitions=["FIREWALL"],
        must_prove_ids=[],
        formal_results=[{"partition_id": "FIREWALL", "property_set_id": None,
                         "candidate_id": CAND, "properties": []}],
        candidate_id=CAND, property_set_id=PSID)
    _check("formal.null_property_set_is_stale", "FIREWALL" in form_null_psid["stale"]
           and not form_null_psid["valid"],
           f"stale={form_null_psid['stale']} valid={form_null_psid['valid']}")

    # ── FORMAL: fully-matched binding is NOT stale ──
    form_match = build_formal_fanin(
        expected_partitions=["FIREWALL"],
        must_prove_ids=[],
        formal_results=[{"partition_id": "FIREWALL", "property_set_id": PSID,
                         "candidate_id": CAND, "properties": []}],
        candidate_id=CAND, property_set_id=PSID)
    _check("formal.matched_binding_not_stale", not form_match["stale"] and form_match["valid"],
           f"stale={form_match['stale']} valid={form_match['valid']}")

    # ── no expectation declared (candidate_id=None): null binding is NOT stale (nothing to enforce) ──
    dyn_noexpect = build_dynamic_fanin(
        expected_job_ids=["J1"],
        job_results=[{"job_id": "J1", "candidate_id": None, "test_verdict": "pass"}],
        candidate_id=None)
    _check("dynamic.no_expectation_null_ok", not dyn_noexpect["stale"] and dyn_noexpect["valid"],
           f"stale={dyn_noexpect['stale']} valid={dyn_noexpect['valid']}")

    passed = sum(1 for t in _results if t[1])
    print(f"\n{passed}/{len(_results)} fan-in binding checks PASS")
    failed = [t[0] for t in _results if not t[1]]
    if failed:
        print("FAILED:", ", ".join(failed))
    return 0 if passed == len(_results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
