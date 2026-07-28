#!/usr/bin/env python3
"""Parse the canonical BB_TEST_BEGIN/CHECK/END markers from a WP-SYS sim log.

WP-SYS markers use the `status=PASS` / `status=FAIL` shape (per evidence-model
§5 and the WP-SYS C++ helpers in tb_sys_main.cpp). The authoritative suite
verdict is the conjunction of:
  * every BB_TEST_END verdict (the last one is the suite terminator emitted
    after the 6th test); AND
  * zero BB_CHECK status=FAIL lines.

Never relaxes a FAIL. A bare "TEST PASS" line without matching markers is NOT
trusted (the parser requires at least one BB_TEST_BEGIN).
"""
import json
import pathlib
import re
import sys


BEGIN_RE = re.compile(r"BB_TEST_BEGIN test_id=(\S+)")
CHECK_RE = re.compile(r"BB_CHECK name=(\S+) status=(PASS|FAIL)")
END_RE = re.compile(r"BB_TEST_END verdict=(\S+) errors=(\d+) warnings=(\d+)")
PROGRESS_RE = re.compile(r"BB_PROGRESS stage=(\S+)")


def main(log_path: str, out_path: str) -> int:
    log = pathlib.Path(log_path)
    txt = log.read_text() if log.exists() else ""
    begins = BEGIN_RE.findall(txt)
    checks = CHECK_RE.findall(txt)
    ends = END_RE.findall(txt)
    progresses = PROGRESS_RE.findall(txt)

    fails = [(name, st) for (name, st) in checks if st == "FAIL"]
    passes = [name for (name, st) in checks if st == "PASS"]
    end_verdicts = [e[0] for e in ends]

    # Authoritative suite verdict: all END verdicts must be "pass" AND no FAIL.
    if end_verdicts and all(v == "pass" for v in end_verdicts) and not fails:
        suite = "pass"
    elif end_verdicts or fails:
        suite = "fail"
    else:
        suite = "unknown"

    # Per-test rollup keyed by BB_TEST_BEGIN id (the C++ emits BEGIN at the
    # very first line of each test; CHECKs that follow belong to the open test
    # until the matching END).
    per_test = []
    current = None
    for line in txt.splitlines():
        m = BEGIN_RE.search(line)
        if m:
            if current is not None:
                per_test.append(current)
            current = {"test_id": m.group(1), "checks": [], "verdict": None}
            continue
        m = CHECK_RE.search(line)
        if m and current is not None:
            current["checks"].append({"name": m.group(1), "status": m.group(2)})
            continue
        m = END_RE.search(line)
        if m and current is not None:
            current["verdict"] = m.group(1)
            current["errors"] = int(m.group(2))
            current["warnings"] = int(m.group(3))
            per_test.append(current)
            current = None

    out = {
        "suite_verdict": suite,
        "bb_test_begin_count": len(begins),
        "bb_test_end_count": len(ends),
        "bb_check_pass_count": len(passes),
        "bb_check_fail_count": len(fails),
        "bb_progress_count": len(progresses),
        "begin_ids": begins,
        "end_verdicts": end_verdicts,
        "failed_checks": fails,
        "per_test": per_test,
        "marker_protocol_conformant": (
            len(begins) > 0 and len(ends) >= 1
        ),
        "no_bare_display_verdict": len(begins) > 0,
    }
    pathlib.Path(out_path).write_text(json.dumps(out, indent=2))
    print(
        "[parse_verdict] suite={} begins={} ends={} pass={} fail={}".format(
            suite, len(begins), len(ends), len(passes), len(fails)
        )
    )
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("usage: parse_verdict.py <sim_stdout.log> <parsed_verdict.json>",
              file=sys.stderr)
        sys.exit(2)
    sys.exit(main(sys.argv[1], sys.argv[2]))
