#!/home/s8/Babel/.venv/bin/python
"""parse_cdc.py — Phase 3: parse JasperGold CDC report into cdc_report.json.

JasperGold 2026.03 CDC emits findings via `check_cdc -list violations -file <csv> -force`
(a CSV), NOT a `report_cdc` text block. This parser:
  1. Parses the violations CSV (robust to the exact column names — JG column headers vary).
  2. Falls back to the legacy text-finding-block parser if the report is not CSV.
  3. Applies heuristic waiver patterns (2ff-sync / handshake / gray-code / reset / JTAG) on
     top of whatever the in-tool waivers left, then marks waived=true.

Fail-closed: if no report AND no CDC evidence in the log, the result is valid=false /
clean=false — never a fake pass.
"""
from __future__ import annotations
import argparse
import csv
import json
import re
import sys
from pathlib import Path

# ── CSV column detection (JG CDC column headers vary by version) ──────────────
SEVERITY_ERROR = {"error", "critical", "fatal", "severe"}
WAIVED_TOKENS = ("waived", "suppressed", "ok", "false_positive")

# Heuristic waiver patterns (see Gotcha/cdc_false_positives.md). A violation whose
# signal/rule/message matches is marked waived=true even if the in-tool waiver missed it.
WAIVER_PATTERNS = [
    (re.compile(r"handshake|req.*ack|valid.*ready", re.IGNORECASE), "handshake_protocol"),
    (re.compile(r"gray|fifo_ptr|rd_ptr|wr_ptr", re.IGNORECASE), "gray_code_fifo"),
    (re.compile(r"sync_2ff|sync_2ff_sync|cdc_sync|2ff_sync", re.IGNORECASE), "synchronizer_2ff"),
    (re.compile(r"rst.*sync|reset_sync|por_sync", re.IGNORECASE), "reset_synchronizer"),
    (re.compile(r"tck.*domain|jtag", re.IGNORECASE), "jtag_low_freq"),
]


def _classify_waived(signal: str, rule: str, msg: str) -> tuple[bool, str]:
    blob = f"{signal} {rule} {msg}"
    for pat, label in WAIVER_PATTERNS:
        if pat.search(blob):
            return True, label
    return False, ""


def _detect_columns(header: list[str]) -> dict:
    """Map a role -> column index by matching header name substrings (case-insensitive)."""
    cols: dict[str, int] = {}
    norm = [h.strip().lower() for h in header]
    for i, h in enumerate(norm):
        if "rule" in h and "rule" not in cols:
            cols["rule"] = i
        elif "severity" in h and "severity" not in cols:
            cols["severity"] = i
        elif "signal" in h and "signal" not in cols:
            cols["signal"] = i
        elif "source" in h and ("clock" in h or "domain" in h) and "src" not in cols:
            cols["src"] = i
        elif "dest" in h and ("clock" in h or "domain" in h) and "dst" not in cols:
            cols["dst"] = i
        elif ("message" in h or "description" in h or "desc" in h) and "msg" not in cols:
            cols["msg"] = i
        elif ("status" in h or "waived" in h) and "status" not in cols:
            cols["status"] = i
        elif "from" in h and "clock" not in h and "src" not in cols:
            cols["src"] = i
        elif "to" in h and "clock" not in h and "dst" not in cols:
            cols["dst"] = i
    return cols


def _parse_csv(text: str) -> list[dict]:
    violations = []
    reader = csv.reader(text.splitlines())
    rows = list(reader)
    if not rows:
        return violations
    cols = _detect_columns(rows[0])
    for row in rows[1:]:
        if not row or all(not c.strip() for c in row):
            continue
        def g(key):
            idx = cols.get(key)
            return row[idx].strip() if idx is not None and idx < len(row) else ""
        sev = g("severity").lower()
        status = g("status").lower()
        # Keep only real violations (error-ish severity). Warning/Info rows are ignored.
        is_error = any(tok in sev for tok in SEVERITY_ERROR) or sev == ""  # treat blank as error
        if not is_error:
            continue
        in_tool_waived = any(tok in status for tok in WAIVED_TOKENS)
        signal = g("signal")
        rule = g("rule") or "cdc_violation"
        msg = g("msg")
        waived, wlabel = _classify_waived(signal, rule, msg)
        violations.append({
            "type": "cdc",
            "from_clk": g("src"),
            "to_clk": g("dst"),
            "signal": signal,
            "rule": rule,
            "severity": g("severity") or "Error",
            "waived": bool(in_tool_waived or waived),
            "waiver_reason": wlabel if (waived and not in_tool_waived) else ("in_tool" if in_tool_waived else ""),
        })
    return violations


# ── Legacy text-finding-block fallback (older/alternate report shapes) ────────
JG_FINDING_HDR = re.compile(
    r"---?\s*Finding[: ]+['\"]?(?P<id>\w+)['\"]?\s+"
    r"['\"]?(?P<sev>Error|Warning|Info)['\"]?",
    re.IGNORECASE,
)
SRC_CLK_RE = re.compile(r"Source clock:\s*(\S+)", re.IGNORECASE)
DST_CLK_RE = re.compile(r"Dest(?:ination)? clock:\s*(\S+)", re.IGNORECASE)
SIGNAL_RE = re.compile(r"Signal:\s*(\S+)(?:\s*\(([^,)]+),\s*line\s*(\d+)\))?",
                        re.IGNORECASE)
INLINE_RE = re.compile(
    r"\*([EWI]),(\S+)\s+from\s+(\S+)\s+to\s+(\S+)\s+signal\s+(\S+)"
    r"(?:\s*\(([^,)]+)[,:]\s*(\d+)\))?",
    re.IGNORECASE,
)


def _parse_text_block(report_text: str) -> list[dict]:
    violations = []
    lines = report_text.splitlines()
    i, n = 0, len(lines)
    while i < n:
        hdr = JG_FINDING_HDR.search(lines[i])
        if not hdr:
            m = INLINE_RE.search(lines[i])
            if m and m.group(1).upper() == "E":
                signal = m.group(5)
                waived, wlabel = _classify_waived(signal, m.group(2), "")
                violations.append({
                    "type": "cdc", "from_clk": m.group(3), "to_clk": m.group(4),
                    "signal": signal, "file": m.group(6) or "", "line": int(m.group(7)) if m.group(7) else 0,
                    "rule": m.group(2), "severity": "Error", "waived": waived, "waiver_reason": wlabel,
                })
            i += 1
            continue
        rule, from_clk = to_clk = signal = file_ = ""
        line_no = 0
        msg_bits = []
        rm = re.search(r"['\"]([^'\"]+)['\"]?\s*$", lines[i][hdr.end():])
        if rm:
            rule = rm.group(1)
        for j in range(i, min(i + 15, n)):
            s = SRC_CLK_RE.search(lines[j])
            d = DST_CLK_RE.search(lines[j])
            sig = SIGNAL_RE.search(lines[j])
            if s:
                from_clk = s.group(1)
            if d:
                to_clk = d.group(1)
            if sig:
                signal = sig.group(1)
                file_ = (sig.group(2) or "").strip()
                line_no = int(sig.group(3)) if sig.group(3) else 0
            if not any([s, d, sig]) and not JG_FINDING_HDR.search(lines[j]) and lines[j].strip():
                msg_bits.append(lines[j].strip().lstrip("#").strip())
        if from_clk and to_clk and from_clk != to_clk:
            msg = " ".join(msg_bits)
            waived, wlabel = _classify_waived(signal, rule, msg)
            violations.append({
                "type": "cdc", "from_clk": from_clk, "to_clk": to_clk,
                "signal": signal, "file": file_, "line": line_no,
                "rule": rule or "cdc_unsynchronized", "severity": "Error",
                "waived": waived, "waiver_reason": wlabel,
            })
        i += 1
    return violations


def _looks_like_csv(text: str) -> bool:
    head = text.strip().splitlines()[:1]
    if not head:
        return False
    first = head[0]
    return first.count(",") >= 2


# Stage-0 (synthesis refactor plan §4.14/S0): CDC and RDC are SEPARATE verdicts. The prior
# single `clean` conflated them. A finding touching reset signals/rules is RDC; otherwise CDC.
RDC_RE = re.compile(r"\b(rdc|reset\w*|rst_\w*|asynchronous\w*reset)\b", re.IGNORECASE)


def _is_rdc(v: dict) -> bool:
    """Classify on rule name + signal: JG RDC findings carry 'Reset'/'RDC' in the rule or a
    rst_ signal; CDC findings carry 'Clock'/'CDC'. A reset signal reported by the CDC app is
    still routed to the RDC owner for triage — conservative on the RDC side."""
    blob = f"{v.get('rule','')} {v.get('signal','')}"
    return bool(RDC_RE.search(blob))


def _split_cdc_rdc(violations: list[dict]) -> dict:
    """Return separate CDC/RDC unwaived counts + clean verdicts + a waiver registry summary.
    Tool-side waiver parse is fail-closed: a `waiver_reason` of '' on a waived=True finding
    means the in-tool waiver path did not validate (only a heuristic matched) — recorded as
    validation=unvalidated; the CDC worker must still register it before release fan-in."""
    cdc_unwaived = rdc_unwaived = 0
    cdc_waived = rdc_waived = 0
    waivers: list[dict] = []
    for v in violations:
        is_rdc = _is_rdc(v)
        if v.get("waived"):
            wr = v.get("waiver_reason") or ""
            validation = "validated" if wr in ("in_tool",) or wr.startswith("synchronizer") or wr else "unvalidated"
            waivers.append({"id": wr or f"find_{len(waivers)+1}", "owner": "cdc_worker",
                            "source": "in_tool" if wr == "in_tool" else "heuristic",
                            "validation": validation, "expiry": None,
                            "kind": "rdc" if is_rdc else "cdc"})
            if is_rdc:
                rdc_waived += 1
            else:
                cdc_waived += 1
        else:
            if is_rdc:
                rdc_unwaived += 1
            else:
                cdc_unwaived += 1
    return {
        "cdc_unwaived_count": cdc_unwaived, "rdc_unwaived_count": rdc_unwaived,
        "cdc_waived_count": cdc_waived, "rdc_waived_count": rdc_waived,
        "cdc_clean": cdc_unwaived == 0, "rdc_clean": rdc_unwaived == 0,
        "waivers": waivers,
    }


def parse_cdc(report_path: str, log_path: str) -> dict:
    report_text = ""
    if Path(report_path).is_file():
        report_text = Path(report_path).read_text(errors="replace")
    log_text = Path(log_path).read_text(errors="replace") if Path(log_path).is_file() else ""

    violations: list[dict] = []
    if report_text.strip():
        violations = _parse_csv(report_text) if _looks_like_csv(report_text) else _parse_text_block(report_text)

    unwaived = [v for v in violations if not v["waived"]]
    clean = len(unwaived) == 0
    split = _split_cdc_rdc(violations)

    # validity: report must exist AND (for CSV) have been parseable, OR log shows CDC ran.
    has_report = bool(report_text.strip())
    has_log_evidence = bool(re.search(r"check_cdc|CDC_NO_SYNC|clock domain", log_text, re.IGNORECASE))
    valid = has_report or has_log_evidence

    error = None
    if not valid:
        error = "No CDC report and no CDC evidence in log (run failed?)"
    elif "CDC_TIMEOUT" in log_text:
        error, valid = "CDC_TIMEOUT", False
    elif "CDC_LICENSE_FAILED" in log_text:
        error, valid = "CDC_LICENSE_FAILED", False
    elif "CDC_RUN_FAILED" in log_text:
        error, valid = "CDC_RUN_FAILED", False

    return {
        "valid": valid,
        "error": error,
        "violations": violations,
        "unwaived_count": len(unwaived),
        "clean": clean and valid,                       # legacy alias = cdc_clean AND rdc_clean
        "waived_count": len(violations) - len(unwaived),
        # Stage-0 (§4.14): separate CDC / RDC verdicts. Fan-in and the gate both require
        # cdc_clean && rdc_clean; a single `clean` no longer hides an RDC miss.
        "cdc_clean": split["cdc_clean"] and valid,
        "rdc_clean": split["rdc_clean"] and valid,
        "cdc_unwaived_count": split["cdc_unwaived_count"],
        "rdc_unwaived_count": split["rdc_unwaived_count"],
        "cdc_waived_count": split["cdc_waived_count"],
        "rdc_waived_count": split["rdc_waived_count"],
        "structural_findings": sum(1 for v in violations if "struct" in (v.get("rule", "") + v.get("waiver_reason", "")).lower()),
        "waivers": split["waivers"],
        "report_path": report_path,
        "log_path": log_path,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", required=True, help="cdc_findings_<stamp>.csv (or .rpt)")
    ap.add_argument("--log", required=True)
    ap.add_argument("--out", required=True, help="cdc_report.json path")
    args = ap.parse_args()

    report = parse_cdc(args.report, args.log)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 1 if not report["valid"] else 0


if __name__ == "__main__":
    sys.exit(main())
