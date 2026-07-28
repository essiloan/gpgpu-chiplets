#!/home/s8/Babel/.venv/bin/python
"""Parse a bb-spec-review markdown artifact into a structured, gated verdict.

ARCH-H0 scope (plan §26.3 items 3 & 5): compute the STRICT pass predicate
    pass = (critical == 0 AND high == 0 AND input_coverage.complete == true)
from honestly-counted severity labels, and refuse a green light when the
reviewer input was incomplete (missing/truncated files). The previous version
keyword-scanned for category words and truncated descriptions to 200 chars with
no severity tally and no verdict — it could not enforce the documented gate.

Out of H0 scope (baseline KC-10 → ARCH-H5): the full per-finding attribution
manifest (file/line/requirement/owner, à la rtl_review_report). This parser
stays deliberately small: it tallies severity, splits the three review
sections, and returns a fail-closed verdict the coordinator can trust.

Python 3.9-safe.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional

SEVERITIES = ("critical", "high", "medium", "low")
_SEV_RE = {
    sev: re.compile(r"\[" + sev.upper() + r"\]", re.IGNORECASE) for sev in SEVERITIES
}
_SECTIONS = ("consistency", "feasibility", "coverage")


def _count_severities(text: str) -> Dict[str, int]:
    return {sev: len(_SEV_RE[sev].findall(text)) for sev in SEVERITIES}


def _extract_section(text: str, name: str) -> List[str]:
    """Return non-empty lines under a `## <name>` heading (until the next `##`)."""
    pat = re.compile(
        r"^\#{1,3}\s*" + re.escape(name) + r"\b.*?$(.*?)(?=^\#{1,3}\s|\Z)",
        re.IGNORECASE | re.MULTILINE | re.DOTALL,
    )
    m = pat.search(text)
    if not m:
        return []
    lines = []
    for ln in m.group(1).splitlines():
        s = ln.strip().lstrip("-*").strip()
        if s:
            lines.append(s)
    return lines


def parse(review_text: str, input_coverage: Optional[dict] = None) -> dict:
    severity = _count_severities(review_text)
    sections = {name: _extract_section(review_text, name) for name in _SECTIONS}
    issues_found = sum(severity.values())

    # Coverage gate: absent evidence of completeness is treated as INCOMPLETE
    # (fail-closed) rather than assumed complete.
    if input_coverage is None:
        coverage_complete = False
        coverage = {"complete": False, "reason": "no input_coverage supplied"}
    else:
        coverage_complete = bool(input_coverage.get("complete", False))
        coverage = input_coverage

    strict_pass = (
        severity["critical"] == 0 and severity["high"] == 0 and coverage_complete
    )

    return {
        "issues_found": issues_found,
        "severity_summary": severity,
        "consistency_issues": sections["consistency"],
        "feasibility_issues": sections["feasibility"],
        "coverage_issues": sections["coverage"],
        "input_coverage": coverage,
        "pass": strict_pass,
        "pass_predicate": "critical==0 AND high==0 AND input_coverage.complete==true",
        "valid": True,
    }


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Parse bb-spec-review markdown into a gated verdict.")
    ap.add_argument("artifact", nargs="?", help="Path to the review markdown (else stdin).")
    ap.add_argument(
        "--input-coverage",
        default=None,
        help="Path to the input_coverage JSON emitted by build_prompt.py "
        "(--coverage-out). Required for pass=true; absent => fail-closed.",
    )
    args = ap.parse_args(argv)

    text = Path(args.artifact).read_text() if args.artifact else sys.stdin.read()

    cov = None
    if args.input_coverage:
        cov_path = Path(args.input_coverage)
        if cov_path.is_file():
            cov = json.loads(cov_path.read_text())

    result = parse(text, cov)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
