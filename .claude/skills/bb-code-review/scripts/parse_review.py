#!/home/s8/Babel/.venv/bin/python
"""Parse code review markdown into structured findings.

ADVISORY review. Emits findings whose fields match rtl_review_report.schema.json
`findings[]`: finding_id, severity, category, file, line, evidence, rationale,
suggested_action, blocking, status. (owner_package / requirement_id are emitted
as null placeholders; the coordinator fills them when routing.)

Expected reviewer line format (see build_prompt.OUTPUT_FORMAT_INSTRUCTION):
  [CRITICAL|HIGH|MEDIUM|LOW] <file>:<line> <category> - <summary>   (+ optional ' [BLOCKING]')
  evidence: <...>
  rationale: <...>
  action: <...>

Findings default blocking=false (advisory). `pass` here is advisory-only:
counts are reported; the coordinator decides gating per BB_RTL_REVIEW_MODE.
"""
from __future__ import annotations
import argparse
import json
import re
import sys

TAG_RE = re.compile(
    r"\[(?P<sev>CRITICAL|HIGH|MEDIUM|LOW)\]\s*"
    r"(?P<rest>.*)$",
    re.IGNORECASE,
)
# <file>:<line> at the start of the rest-of-line (line optional)
LOC_RE = re.compile(r"^\s*(?P<file>[^\s:]+\.(?:sv|v))(?::(?P<line>\d+))?\s*(?P<tail>.*)$")
FIELD_RE = re.compile(r"^\s*(evidence|rationale|action)\s*:\s*(.*)$", re.IGNORECASE)


def parse(review_text: str) -> dict:
    findings = []
    lines = review_text.splitlines()
    n = len(lines)
    i = 0
    fid = 0
    while i < n:
        m = TAG_RE.search(lines[i])
        if not m:
            i += 1
            continue
        fid += 1
        sev = m.group("sev").lower()
        rest = m.group("rest").strip()
        blocking = bool(re.search(r"\[BLOCKING\]", rest, re.IGNORECASE))
        rest = re.sub(r"\[BLOCKING\]", "", rest, flags=re.IGNORECASE).strip()

        file_, line_no, tail = "", None, rest
        lm = LOC_RE.match(rest)
        if lm:
            file_ = lm.group("file")
            line_no = int(lm.group("line")) if lm.group("line") else None
            tail = lm.group("tail").strip()
        # category — first word/token of tail before ' - ' separator
        category = "general"
        summary = tail
        sep = re.split(r"\s[-—]\s", tail, maxsplit=1)
        if len(sep) == 2:
            category = sep[0].strip() or "general"
            summary = sep[1].strip()

        # scan following lines for evidence/rationale/action until next tag
        evidence = rationale = action = ""
        j = i + 1
        while j < n and not TAG_RE.search(lines[j]):
            fm = FIELD_RE.match(lines[j])
            if fm:
                key = fm.group(1).lower()
                val = fm.group(2).strip()
                if key == "evidence":
                    evidence = val
                elif key == "rationale":
                    rationale = val
                elif key == "action":
                    action = val
            j += 1

        findings.append({
            "finding_id": f"CR-{fid:03d}",
            "severity": sev,
            "category": category,
            "owner_package": None,
            "file": file_,
            "line": line_no,
            "requirement_id": None,
            "evidence": evidence or summary,
            "rationale": rationale,
            "suggested_action": action,
            "blocking": blocking,
            "status": "open",
        })
        i = j

    counts = {"critical": 0, "high": 0, "medium": 0, "low": 0}
    for f in findings:
        counts[f["severity"]] = counts.get(f["severity"], 0) + 1
    blocking_count = sum(1 for f in findings if f["blocking"])

    # Advisory pass: no BLOCKING findings. (Gating decision belongs to the
    # coordinator per BB_RTL_REVIEW_MODE; this is a convenience signal only.)
    advisory_pass = blocking_count == 0

    return {
        "advisory": True,
        "findings": findings,
        "counts": counts,
        "total": len(findings),
        "blocking_count": blocking_count,
        "advisory_pass": advisory_pass,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("review_file", nargs="?", default=None)
    ap.add_argument("-o", "--out", default=None)
    args = ap.parse_args()
    text = open(args.review_file).read() if args.review_file else sys.stdin.read()
    result = parse(text)
    if args.out:
        open(args.out, "w").write(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
