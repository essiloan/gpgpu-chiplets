#!/home/s8/Babel/.venv/bin/python
"""emit_rtl_review_report.py — deterministic emitter for the RTL review-stage report.

Closes a harness gap (2026-07-23): bba-rtl-review is a pure read-only evaluator
(tools: Read/Grep/Glob/Bash — no Write/Edit) whose spec requires it to emit
designs/<name>/rtl/reports/rtl_review_report.json, but no producer script existed and the
Write tool is fail-closed on rtl/reports/ by the ownership manifest. The other read-only
evaluators (bba-rtl-static, bba-rtl-release) emit their reports via Bash + an approved script;
this gives the review worker the same pattern.

The review worker composes its structured findings JSON (from Read/Grep/Glob analysis) and hands
it to this script via --findings-json <file>; the script normalizes + validates against
rtl_review_report.schema.json and writes the report atomically. No EDA is run. The worker never
asserts a raw pass — status is carried from its evidence but the schema + blocking-finding rule
are enforced here (a blocking finding with status pass is rejected).

Usage:
  emit_rtl_review_report.py --design gpgpu_chiplets --flow-id RTL-... \
      --rtl-candidate-id RTL-C-0027 --findings-json <worker_findings.json> \
      --out designs/gpgpu_chiplets/rtl/reports/rtl_review_report.json
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"
_SEVERITY = {"critical", "high", "medium", "low"}
_STATUS = {"pass", "fail", "tool_error", "not_run", "partial", "unknown"}
_GRADES = {"regex-advisory", "syntax-style", "compile-elaborated",
           "superlint-structural", "superlint-formal"}


class EmitError(Exception):
    def __init__(self, code: str, detail: str):
        super().__init__(f"{code}: {detail}")
        self.code = code
        self.detail = detail


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _norm_finding(f: dict) -> dict:
    """Normalize one finding to the schema: severity in {critical,high,medium,low} (map
    info→low), line to int|null (a range string like '224-297' → its first integer)."""
    sev = str(f.get("severity", "")).lower()
    if sev == "info":
        sev = "low"
    if sev not in _SEVERITY:
        raise EmitError("BAD_SEVERITY", f"{f.get('finding_id')}: severity {sev!r} not in {sorted(_SEVERITY)} (info→low allowed)")
    line = f.get("line")
    if isinstance(line, str):
        head = line.split("-", 1)[0].strip()
        line = int(head) if head.isdigit() else None
    elif not isinstance(line, int):
        line = None
    out = {
        "finding_id": str(f["finding_id"]),
        "severity": sev,
        "category": str(f.get("category", "unspecified")),
        "owner_package": str(f.get("owner_package", "unassigned")),
        "file": str(f.get("file", "n/a")),
        "line": line,
        "requirement_id": f.get("requirement_id"),
        "evidence": str(f.get("evidence", "")),
        "rationale": str(f.get("rationale", "")),
        "suggested_action": str(f.get("suggested_action", "")),
        "blocking": bool(f.get("blocking", False)),
        "status": str(f.get("status", "open")),
    }
    return out


def build_report(args, findings_doc: dict) -> dict:
    findings_in = findings_doc.get("findings", [])
    findings = [_norm_finding(f) for f in findings_in]

    status = args.status or findings_doc.get("status")
    if status not in _STATUS:
        raise EmitError("BAD_STATUS", f"status {status!r} not in {sorted(_STATUS)}")
    grade = args.evidence_grade or findings_doc.get("evidence_grade", "compile-elaborated")
    if grade not in _GRADES:
        raise EmitError("BAD_GRADE", f"evidence_grade {grade!r} not in {sorted(_GRADES)}")

    # Binding rule: a blocking finding cannot coexist with an overall pass.
    blocking = [f["finding_id"] for f in findings if f["blocking"]]
    if status == "pass" and blocking:
        raise EmitError("BLOCKING_WITH_PASS",
                        f"status=pass but blocking findings present: {blocking} — a blocking "
                        "finding must gate the review (fail-closed)")

    report = {
        "schema_version": "1.0",
        "artifact_type": "rtl_review_report",
        "design_name": args.design,
        "flow_id": args.flow_id,
        "run_tag": args.rtl_candidate_id,
        "stage": "review",
        "worker": "bba-rtl-review",
        "status": status,
        "evidence_grade": grade,
        "started_at": findings_doc.get("started_at", _now()),
        "ended_at": findings_doc.get("ended_at", _now()),
        "rtl_candidate_id": args.rtl_candidate_id,
        "findings": findings,
        "dimensions_checked": findings_doc.get("dimensions_checked", []),
    }
    for opt in ("input_ids", "tool_evidence", "inputs", "outputs", "attempt",
                "failure", "change_request", "lesson_candidates", "decision_trace_id"):
        if opt in findings_doc:
            report[opt] = findings_doc[opt]

    import jsonschema
    schema = json.loads((SCHEMA_DIR / "rtl_review_report.schema.json").read_text())
    try:
        jsonschema.Draft7Validator(schema).validate(report)
    except jsonschema.ValidationError as e:
        raise EmitError("SCHEMA_INVALID", f"@ {list(e.path)}: {e.message}") from e
    return report


def atomic_write(path: Path, report: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(report, indent=2, ensure_ascii=False) + "\n"
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".tmp_review_", suffix=".json")
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(payload)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def main() -> int:
    ap = argparse.ArgumentParser(description="Emit + validate the RTL review-stage report.")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", required=True)
    ap.add_argument("--rtl-candidate-id", required=True)
    ap.add_argument("--findings-json", required=True,
                    help="worker-composed JSON: {status, evidence_grade, findings[], dimensions_checked, ...}")
    ap.add_argument("--status", default=None, help="override status (else from findings-json)")
    ap.add_argument("--evidence-grade", default=None)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    try:
        doc = json.loads(Path(args.findings_json).read_text())
        report = build_report(args, doc)
        atomic_write(Path(args.out), report)
    except EmitError as e:
        print(json.dumps({"ok": False, "code": e.code, "error": e.detail}), file=sys.stderr)
        return 2
    except (FileNotFoundError, json.JSONDecodeError) as e:
        print(json.dumps({"ok": False, "code": "INPUT_ERROR", "error": str(e)}), file=sys.stderr)
        return 2

    print(json.dumps({"ok": True, "out": args.out, "rtl_candidate_id": args.rtl_candidate_id,
                      "status": report["status"], "findings": len(report["findings"]),
                      "blocking": sum(1 for f in report["findings"] if f["blocking"])}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
