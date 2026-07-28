#!/usr/bin/env python3
"""Parse the canonical BB_TEST_END suite terminator from a WP-COMPUTE sim log.

Reads the sim stdout log, extracts every BB_TEST_BEGIN / BB_CHECK / BB_TEST_END
marker, and emits parsed_verdict.json with the authoritative suite verdict.

The authoritative verdict is the LAST BB_TEST_END line (emitted by suite_end()
in tb_wp_compute.sv). VB-01 guarantees that any BB_CHECK FAIL forces that
verdict to fail even when all SVAs pass.
"""
import json
import pathlib
import re
import sys


def main(log_path: str, out_path: str) -> int:
    log = pathlib.Path(log_path)
    txt = log.read_text() if log.exists() else ""
    begin = re.findall(r"BB_TEST_BEGIN test_id=(\S+)", txt)
    checks_fail = len(re.findall(r"BB_CHECK result=FAIL\b", txt))
    checks_pass = len(re.findall(r"BB_CHECK result=PASS\b", txt))
    ends = re.findall(r"BB_TEST_END verdict=(\S+)", txt)
    verdict = ends[-1] if ends else "unknown"
    out = {
        "suite_verdict": verdict,
        "bb_test_begin_count": len(begin),
        "bb_test_end_count": len(ends),
        "bb_check_fail_count": checks_fail,
        "bb_check_pass_count": checks_pass,
        "last_end_verdict": ends[-1] if ends else None,
        "begin_ids": begin,
    }
    pathlib.Path(out_path).write_text(json.dumps(out, indent=2))
    print(
        "[parse_verdict] suite_verdict={} fails={} pass={}".format(
            verdict, checks_fail, checks_pass
        )
    )
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("usage: parse_verdict.py <sim_stdout.log> <parsed_verdict.json>", file=sys.stderr)
        sys.exit(2)
    sys.exit(main(sys.argv[1], sys.argv[2]))
