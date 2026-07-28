#!/home/s8/Babel/.venv/bin/python
"""O13 (HV-HARNESS-SWEEP-01): bb_test_end must not $finish on PASS.

A generated TB that defines bb_test_end() with an unconditional $finish on the pass
branch silently terminates the entire suite after the first passing test (the WP-DRAM
defect: 6/7 declared tests never ran). The harness-side deterministic prevention is the
structural lint in parse_tb_lint.py::_check_bb_test_end_no_finish — it flags any
bb_test_end task/function whose body contains $finish/$stop as HIGH.

Mutation: remove the $finish from the helper body → no issue raised. Revert the check
(add $finish back) → HIGH issue fires. This proves the check is not silently absent.
"""
from __future__ import annotations

import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".claude" / "skills" / "bb-generate-tb" / "scripts"))

from parse_tb_lint import _check_bb_test_end_no_finish, _structural_check  # noqa: E402


# The WP-DRAM-style buggy TB: bb_test_end $finish'es on PASS.
_BUGGY_TB = """\
`timescale 1ns/1ps
module tb_top;
  initial begin
    run_suite();
    $finish;
  end

  task bb_test_end(input verdict);
    if (verdict) begin
      $display("BB_TEST_END verdict=pass");
      $finish;   // BUG: terminates sim after first passing test
    end else begin
      $display("BB_TEST_END verdict=fail");
    end
  endtask

  task run_suite;
    bb_test_end(1);
    bb_test_end(0);  // never runs
  endtask
endmodule
"""

# Fixed TB: bb_test_end only records; only the top-level orchestrator $finish'es.
_FIXED_TB = """\
`timescale 1ns/1ps
module tb_top;
  initial begin
    run_suite();
    $finish;   // OK: only the suite orchestrator ends sim
  end

  task bb_test_end(input verdict);
    if (verdict) $display("BB_TEST_END verdict=pass");
    else         $display("BB_TEST_END verdict=fail");
    // NO $finish here — record only, then return; advance to next test.
  endtask

  task run_suite;
    bb_test_end(1);
    bb_test_end(0);  // now runs
  endtask
endmodule
"""


def test_buggy_tb_flagged() -> None:
    issues = _check_bb_test_end_no_finish(_BUGGY_TB)
    assert len(issues) == 1, f"expected 1 HIGH issue, got {issues}"
    assert issues[0]["severity"] == "HIGH"
    msg = issues[0]["message"]
    assert "bb_test_end" in msg
    assert "$finish" in msg or "terminate" in msg.lower()


def test_fixed_tb_clean() -> None:
    issues = _check_bb_test_end_no_finish(_FIXED_TB)
    assert issues == [], f"expected no issues for fixed TB, got {issues}"


def test_structural_check_integration_catches_bug(tmp_path: Path) -> None:
    """The full _structural_check (called by Phase-3 lint) must surface the bb_test_end
    $finish as HIGH — i.e. it integrates with the existing pipeline, not just a helper."""
    tb = tmp_path / "tb_top.sv"
    tb.write_text(_BUGGY_TB)
    issues = _structural_check(str(tb))
    highs = [i for i in issues if i["severity"] == "HIGH"
             and "bb_test_end" in i.get("message", "")]
    assert highs, f"expected a HIGH bb_test_end issue, got {issues}"


def test_structural_check_clean_for_fixed_tb(tmp_path: Path) -> None:
    tb = tmp_path / "tb_top.sv"
    tb.write_text(_FIXED_TB)
    issues = _structural_check(str(tb))
    bb_issues = [i for i in issues if "bb_test_end" in i.get("message", "")]
    assert bb_issues == [], f"fixed TB must not raise bb_test_end issues, got {bb_issues}"


def test_mutation_revert_breaks_detection() -> None:
    """If we put the $finish back in the helper, detection MUST fire. (Equivalently,
    if the check were deleted, the buggy TB would pass lint_clean with no warning.)"""
    # Simulate the buggy helper by reverting the fix in the TB source:
    src = _FIXED_TB.replace(
        "    // NO $finish here — record only, then return; advance to next test.",
        "    $finish;  // mutation: put the bug back")
    issues = _check_bb_test_end_no_finish(src)
    assert issues, "mutation: re-introduced $finish in bb_test_end must be detected"


def test_no_bb_test_end_no_false_positive() -> None:
    """A TB that has no bb_test_end helper at all must not raise this check
    (the top-level $finish is allowed and caught by the existing check, not this one)."""
    plain_tb = """\
`timescale 1ns/1ps
module tb;
  initial begin
    $display("hello");
    $finish;
  end
endmodule
"""
    issues = _check_bb_test_end_no_finish(plain_tb)
    assert issues == [], f"plain TB must not trigger bb_test_end check, got {issues}"


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("test", nargs="?")
    a = ap.parse_args()
    fns = [(n, fn) for n, fn in sorted(globals().items())
           if n.startswith("test_") and callable(fn)]
    if a.list:
        for n, _ in fns:
            print(n)
        raise SystemExit(0)
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        # Look the named test up in globals(); referencing the comprehension's loop
        # variable here would be a NameError (it does not leak out of the comprehension).
        target = [(a.test, globals()[a.test])] if a.test else fns
        failures = 0
        for name, fn in target:
            sub = td / name
            sub.mkdir()
            try:
                # _structural_check tests want a tmp_path; the pure helpers don't.
                import inspect
                if "tmp_path" in inspect.signature(fn).parameters:
                    fn(sub)
                else:
                    fn()
                print(f"PASS {name}")
            except Exception as e:
                print(f"FAIL {name}: {type(e).__name__}: {e}")
                failures += 1
        if failures:
            print(f"{failures} test(s) FAILED")
            raise SystemExit(1)
        print(f"All {len(target)} bb_test_end structural-check tests PASS")
