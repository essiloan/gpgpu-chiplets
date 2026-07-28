#!/home/s8/Babel/.venv/bin/python
"""Unit tests + negative mutations for parse_jasper.py (HV-PARSER-01 patch).

Covers:
  - JasperGold canonical table-row format "[<idx>] <hier.name> <status> <engine> <bound> <time>"
  - Legacy bare "<name>  <status>" format
  - Hierarchical-prefix stripping (wp_top.PROP -> PROP)
  - :preconditionN sub-property skipping (must NOT downgrade a falsified assert to covered)
  - engine/bound/counterexample_ref extraction
  - not_run emission for unseen must_prove
  - negative mutations: each mutation MUST be caught (the parser MUST not silently mis-parse)
"""
from __future__ import annotations
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from parse_jasper import parse_jasper  # noqa: E402


def _write_log(tmp_path: Path, name: str, body: str) -> Path:
    p = tmp_path / name
    p.write_text(body)
    return p


CANONICAL_TABLE_LOG = """\
Jasper Apps Analysis Session - foo
% analyze -sv09 foo.sv
% elaborate -top foo
INFO (IPF057): 0.0.N: The property "wp_top.P_GATE" was proven in 0.00 s.
INFO (IPF055): 0.0.N: A counterexample (cex) with 8 cycles was found for the property "wp_top.P1_ONE_REQ" in 0.01 s.
INFO (IPF047): 0.0.N: The cover property "wp_top.P_GATE:precondition1" was covered in 1 cycles in 0.00 s.

==============================================================
RESULTS
==============================================================
[1]   wp_top.a_aw_stable:precondition1                                  covered         N             1    0.000 s
[2]   wp_top.P_GATE                                                     proven          N      Infinite    0.000 s
[3]   wp_top.P2_NO_ADMIT                                                proven          N      Infinite    0.000 s
[4]   wp_top.P1_ONE_REQ                                                 cex             N             8    0.005 s
[5]   wp_top.P1_ONE_REQ:precondition1                                   covered         N         2 - 6    0.005 s
"""


def test_canonical_table_format(tmp_path):
    log = _write_log(tmp_path, "jg.log", CANONICAL_TABLE_LOG)
    d = parse_jasper(log_path=log, partition_id="M13HIPI",
                     must_prove=["P_GATE", "P2_NO_ADMIT", "P1_ONE_REQ"],
                     process_rc=0, extra_reports=[])
    assert isinstance(d, dict)
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    # P_GATE + P2_NO_ADMIT proven; P1_ONE_REQ falsified (cex)
    assert props["P_GATE"]["status"] == "proven"
    assert props["P2_NO_ADMIT"]["status"] == "proven"
    assert props["P1_ONE_REQ"]["status"] == "falsified"
    # counterexample_ref carries bound + engine
    assert "bound=8" in props["P1_ONE_REQ"]["counterexample_ref"]
    assert props["P1_ONE_REQ"]["engine"] == "N"
    # :precondition1 sub-properties MUST be skipped (no key clobber)
    assert "P_GATE:precondition1" not in props
    assert "P1_ONE_REQ:precondition1" not in props
    # a_aw_stable:precondition1 was skipped — not present as bare 'a_aw_stable' either
    assert "a_aw_stable" not in props
    # aggregate counts
    assert d["metrics"]["must_prove_proven"] == 2
    assert d["metrics"]["falsified"] == 1


def test_legacy_bare_format(tmp_path):
    log = _write_log(tmp_path, "legacy.log", """\
Jasper Apps Analysis Session
P_GATE  proven
P2      proved
BAD     cex
""")
    d = parse_jasper(log_path=log, partition_id="LEG",
                     must_prove=["P_GATE", "P2", "BAD"],
                     process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["P_GATE"]["status"] == "proven"
    assert props["P2"]["status"] == "proven"  # 'proved' normalized
    assert props["BAD"]["status"] == "falsified"


def test_not_run_for_unseen_must_prove(tmp_path):
    log = _write_log(tmp_path, "jg.log", "[1]   wp_top.A   proven   N   Infinite   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                 must_prove=["A", "MISSING"], process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["A"]["status"] == "proven"
    assert props["MISSING"]["status"] == "not_run"
    assert props["MISSING"]["must_prove"] is True


def test_hierarchical_prefix_strip(tmp_path):
    log = _write_log(tmp_path, "jg.log",
                     "[1]   dut.u1.u2.MY_ASSERT   proven   N   Infinite   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                 must_prove=["MY_ASSERT"], process_rc=0, extra_reports=[])
    assert d["formal_result"]["properties"][0]["property_id"] == "MY_ASSERT"
    assert d["formal_result"]["properties"][0]["must_prove"] is True


# ─────────────────────────────────────────────────────────────────────────────
# NEGATIVE MUTATIONS — each mutation MUST break a test above. This proves the
# parser is not silently mis-parsing (per HV-PARSER-01 + coordinator directive).
# Run as: pytest --mutation-grep to verify a mutation in the parser source is
# caught by at least one test here.
# ─────────────────────────────────────────────────────────────────────────────

def test_mutation_table_row_regex_deleted(tmp_path):
    """M1: JASPER_TABLE_ROW_RE is the ONLY path that recognizes canonical table rows.
    A log with ONLY table-format rows (no The-property-X-was-proven INFO lines)
    MUST yield the properties. If the regex were deleted, every table-format
    property would silently become not_run — this test catches that regression."""
    table_only = (
        "RESULTS\n"
        "[1]   wp_top.P_GATE   proven   N   Infinite   0.0 s\n"
        "[2]   wp_top.P2   proven   N   Infinite   0.0 s\n"
    )
    log = _write_log(tmp_path, "m1.log", table_only)
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["P_GATE", "P2"], process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["P_GATE"]["status"] == "proven"
    assert props["P2"]["status"] == "proven"
def test_mutation_precondition_skip_deleted(tmp_path):
    """M2: remove the ':precondition' skip — P_GATE:precondition1 (covered) would
    clobber P_GATE (proven) if it appears later in the log. Currently skipped."""
    log_text = CANONICAL_TABLE_LOG + "[99]   wp_top.P_GATE:precondition1   covered   N   1   0.0 s\n"
    log = _write_log(tmp_path, "m2.log", log_text)
    d = parse_jasper(log_path=log, partition_id="P",
                 must_prove=["P_GATE"], process_rc=0, extra_reports=[])
    # P_GATE MUST stay proven, not downgraded to covered by its precondition sub-cover.
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["P_GATE"]["status"] == "proven"


def test_mutation_status_classifier_breaks(tmp_path):
    """M3: if _classify_line returns None for 'cex', P1_ONE_REQ would disappear
    (not even not_run, because it WAS seen). Verify cex -> falsified."""
    log = _write_log(tmp_path, "m3.log", "[1]   x.BAD   cex   N   5   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                 must_prove=["BAD"], process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["BAD"]["status"] == "falsified"


# ─────────────────────────────────────────────────────────────────────────────
# O8 (HV-HARNESS-SWEEP-01): must-prove cover goal satisfied by 'covered' (not 'proven'),
# and 'bounded' reported in its OWN bucket (not lumped into 'undetermined').
# ─────────────────────────────────────────────────────────────────────────────

def test_cover_goal_must_prove_satisfied_by_covered(tmp_path):
    """A must-prove COVER goal is satisfied by status 'covered', NOT 'proven'.
    If the parser required 'proven' for cover goals, this would formal_pass=False."""
    log = _write_log(tmp_path, "cov.log",
                     "[1]   wp_top.COV_HIT_AT_LEAST_ONCE   covered   N   3   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["COV_HIT_AT_LEAST_ONCE"], process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["COV_HIT_AT_LEAST_ONCE"]["kind"] == "cover"
    assert props["COV_HIT_AT_LEAST_ONCE"]["status"] == "covered"
    # cover-goal satisfaction: must_prove_proven counts the covered cover goal
    assert d["metrics"]["must_prove_total"] == 1
    assert d["metrics"]["must_prove_proven"] == 1, \
        f"cover-goal-covered must count as satisfied; got {d['metrics']}"
    assert d["formal_pass"] is True, \
        f"cover-goal-covered must close formal_pass; got proof_verdict={d['proof_verdict']}"


def test_bounded_reported_in_own_bucket_not_undetermined(tmp_path):
    """A 'bounded' result (proven only to a depth, not exhaustively) MUST land in its
    OWN bounded bucket — NOT be silently merged into 'undetermined'. If it were, the
    bounded count would be 0 and undetermined would absorb it."""
    log = _write_log(tmp_path, "b.log",
                     "[1]   wp_top.P_ONLY_BOUNDED   bounded   Hp   32   0.0 s\n"
                     "[2]   wp_top.P_PROVEN_FULL    proven    N   Infinite   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["P_PROVEN_FULL"], process_rc=0, extra_reports=[])
    props = {p["property_id"]: p for p in d["formal_result"]["properties"]}
    assert props["P_ONLY_BOUNDED"]["status"] == "bounded"
    # bounded bucket carries the count; undetermined stays 0 (NOT lumped together)
    assert d["metrics"]["bounded"] == 1, \
        f"bounded must be its own bucket; got metrics={d['metrics']}"
    assert d["metrics"]["undetermined"] == 0, \
        f"bounded must NOT be folded into undetermined; got metrics={d['metrics']}"


def test_mutation_cover_goal_requires_proven_breaks(tmp_path):
    """M-O8: if _mp_satisfied required 'proven' for cover goals too, a covered cover goal
    would NOT close formal_pass. Verify the current code accepts covered for covers."""
    log = _write_log(tmp_path, "m.log",
                     "[1]   wp_top.COV   covered   N   1   0.0 s\n")
    d = parse_jasper(log_path=log, partition_id="P",
                     must_prove=["COV"], process_rc=0, extra_reports=[])
    # If this fails, someone reverted the cover-goal-covered satisfaction.
    assert d["formal_pass"] is True, \
        f"mutation check: covered must_prove goal must pass; got {d['proof_verdict']}"


if __name__ == "__main__":
    import tempfile
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        for name, fn in sorted(globals().items()):
            if not name.startswith("test_") or not callable(fn):
                continue
            try:
                fn(td)
                print(f"PASS {name}")
            except Exception as e:
                print(f"FAIL {name}: {type(e).__name__}: {e}")
                raise
    print("All parse_jasper tests PASS")
