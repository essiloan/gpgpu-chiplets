#!/home/s8/Babel/.venv/bin/python
"""parse_lint.py — Phase 3: normalize JasperGold Superlint / xrun / slang output.

FAIL-CLOSED FOR ALL ENGINES (development plan §4.5, §4.6, §10.5).

The previous parser only failed closed for slang/None: for engine=="jaspergold"
with zero parsed findings it happily reported src_clean=true/clean=true — a
false-green on RTL that was never analyzed. This version derives a TYPED status
    pass | fail | tool_error | not_run | partial | unknown
from three kinds of evidence and grants a clean pass ONLY on genuine `pass`:

  1. Process evidence   — exit code, timeout, signal (from the summary log).
  2. Completion evidence— expected native report exists + non-empty; analyze /
                          elaborate / extract / report BB_* markers present;
                          analyzed file count == expected.
  3. Semantic evidence  — no fatal setup message; violation / diagnostic counts.

Fail-closed matrix (§10.5):
  process rc != 0                         -> tool_error (setup) / fail (design)
  timeout / signal                        -> tool_error
  expected report missing or empty        -> tool_error
  analyzed file count != expected         -> partial
  top not elaborated                      -> fail
  fatal setup message                     -> fail
  parser doesn't recognize report format  -> unknown
  violations/errors > 0                   -> fail
  no diagnostics + valid completion       -> pass  (ONLY here is clean=true)

Backward-compat fields (clean/src_clean/tb_clean/status/error) are still emitted
but DERIVED so that only typed_status=="pass" yields clean=true. `status` keeps
the legacy "ok"/"error" vocabulary for old callers; `typed_status` is the new
schema-aligned field.
"""
from __future__ import annotations
import argparse
import csv as csvmod
import io
import json
import re
import sys
from pathlib import Path

# ── JasperGold finding block (legacy text form, still tolerated) ─────────────
JG_FINDING_HDR = re.compile(
    r"---?\s*Finding[: ]+['\"]?(?P<id>[^'\"\s]+)['\"]?\s+"
    r"['\"]?(?P<sev>Error|Warning|Info)['\"]?",
    re.IGNORECASE,
)
JG_FILELINE = re.compile(
    r"File:\s*(?P<file>[^,]+?),\s*Line:\s*(?P<line>\d+)"
    r"(?:,\s*Column:\s*(?P<col>\d+))?",
    re.IGNORECASE,
)
JG_INLINE = re.compile(
    r"\*(?P<sev>[EWI]),(?P<rule>[^,\s]+)\s*\((?P<file>[^:)]+)"
    r":(?P<line>\d+)(?::(?P<col>\d+))?\)\s*(?P<msg>.*)$"
)

# ── xrun / xmvlog ────────────────────────────────────────────────────────────
XRUN_DIAG = re.compile(
    r"(?P<tool>xmvlog|xrun|xmelab|xmsc|ncvlog):\s*\*(?P<sev>[EWI]),"
    r"(?P<rule>[^,\s]+)\s*\((?P<file>[^,)]+),\s*(?P<line>\d+)\)\s*(?P<msg>.*)$"
)

# ── slang clang-style diagnostics ────────────────────────────────────────────
SLANG_DIAG = re.compile(
    r"^(?P<file>[^:\s][^:]*):(?P<line>\d+):(?P<col>\d+):\s*"
    r"(?P<sev>error|warning|note):\s*(?P<msg>.*?)(?:\s*\[-W(?P<rule>[^\]]+)\])?\s*$"
)

# Fatal setup / tool-breakage patterns (deck/env broken, NOT a design verdict).
# Tuned to UNAMBIGUOUS breakage strings — must NOT match benign banners such as
# JasperGold's "successfully checked out license 'jasper_papp'". Note ERS033
# ("Reset information is not defined") is deliberately excluded: it is expected
# in structural extract mode and is only a note, not a tool error.
FATAL_SETUP = re.compile(
    r"invalid command name|can't read \"|command not found|"
    r"No such file or directory|Address already in use|"
    r"(?:unable to|cannot|could not|failed to) (?:open|create|start|acquire|check ?out)|"
    r"(?:error|unable|failed)[^\n]*licen[sc]e|"
    r"licen[sc]e[^\n]*(?:fail|denied|expired|unavailable|not available|queue|checkout error)|"
    r"papp[^\n]*(?:fail|denied|unavailable)|FATAL",
    re.IGNORECASE,
)

# PLACEHOLDER_PARSERS


def _is_src(path: str) -> bool:
    return ("/src/" in path or "/rtl/" in path
            or path.startswith("src/") or path.startswith("rtl/"))


def _is_tb(path: str) -> bool:
    return "/tb/" in path or "_tb." in path or path.startswith("tb_")


def _parse_jaspergold_text(content: str) -> list[dict]:
    """Legacy text finding blocks + inline *E,/*W forms (kept for tolerance)."""
    findings: list[dict] = []
    lines = content.splitlines()
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        hdr = JG_FINDING_HDR.search(line)
        if hdr:
            sev = hdr.group("sev").capitalize()
            rule = ""
            rm = re.search(r"['\"]([^'\"]+)['\"]?\s*$", line[hdr.end():])
            if rm:
                rule = rm.group(1)
            file_, lineno, col = None, None, None
            msg_bits = []
            for j in range(i, min(i + 15, n)):
                fl = JG_FILELINE.search(lines[j])
                if fl:
                    file_ = fl.group("file").strip().lstrip("#").strip()
                    lineno = int(fl.group("line"))
                    col = int(fl.group("col")) if fl.group("col") else 0
                    break
            for j in range(i + 1, min(i + 6, n)):
                if JG_FILELINE.search(lines[j]) or JG_FINDING_HDR.search(lines[j]):
                    continue
                txt = lines[j].strip().lstrip("#").strip()
                if txt:
                    msg_bits.append(txt)
                if len(msg_bits) >= 2:
                    break
            if file_:
                findings.append({
                    "file": file_, "line": lineno or 0, "col": col or 0,
                    "rule": rule or "jaspergold",
                    "msg": " ".join(msg_bits) or hdr.group(0), "severity": sev,
                })
            i += 1
            continue
        m = JG_INLINE.search(line)
        if m:
            sev = {"E": "Error", "W": "Warning", "I": "Info"}[m.group("sev").upper()]
            findings.append({
                "file": m.group("file").strip(), "line": int(m.group("line")),
                "col": int(m.group("col")) if m.group("col") else 0,
                "rule": m.group("rule"), "msg": m.group("msg").strip().rstrip(","),
                "severity": sev,
            })
        i += 1
    return findings


# Severity words the Superlint CSV may emit, mapped to our three buckets.
_SEV_MAP = {
    "error": "Error", "fatal": "Error", "violation": "Error",
    "warning": "Warning", "warn": "Warning", "caution": "Warning",
    "info": "Info", "note": "Info", "review": "Info",
}


def parse_superlint_csv(csv_text: str) -> tuple[list[dict] | None, str | None]:
    """Parse the JasperGold Superlint native CSV. Returns (findings, err).

    The real 2026.03 report is a SECTIONED CSV, e.g.:
        Title: Jasper(R) - Superlint Violation/Property Report
        ...
        Section 2: <DOMAIN> Domain:
        Section 2.1: VIOLATIONS SUMMARY
        "Category",...,"Total"
        Section 2.2: VIOLATIONS DETAILS  -  <CATEGORY>
        "Severity","Rule",...,"Source Location",...
        "Error","...","...","/path/x.sv :12 ",...
        ...
        Section 1.1: PROPERTIES SUMMARY        <- formal AUTO_* props, NOT gated
                                                  in structural mode
    Structural-mode gate policy: only rows under a `VIOLATIONS DETAILS` section
    are lint findings. AUTO_FORMAL properties (dead_code, etc.) that are
    `Unprocessed` in structural extract are expected and NOT counted as errors.

    A recognized Superlint report with no VIOLATIONS DETAILS rows -> ([], None) =
    0 violations = eligible for pass. err != None => format not recognized
    (caller maps to 'unknown').
    """
    if not csv_text.strip():
        return None, "empty csv"
    low = csv_text.lower()
    is_superlint = ("superlint" in low or "violation/property report" in low
                    or "violations details" in low or "properties summary" in low)
    if not is_superlint:
        return _parse_flat_csv(csv_text)

    lines = csv_text.splitlines()
    findings: list[dict] = []
    current_heading = ""
    i, n = 0, len(lines)

    def is_row(s: str) -> bool:
        return s.lstrip().startswith('"')

    while i < n:
        stripped = lines[i].strip()
        if stripped.lower().startswith("section"):
            current_heading = stripped.upper()
            i += 1
            continue
        if is_row(lines[i]):
            block = []
            while i < n and is_row(lines[i]):
                block.append(lines[i])
                i += 1
            try:
                rows = list(csvmod.reader(io.StringIO("\n".join(block))))
            except Exception:
                continue
            if not rows:
                continue
            if "VIOLATION" in current_heading and "DETAIL" in current_heading:
                header = [h.strip().lower() for h in rows[0]]

                def col(*names):
                    for nm in names:
                        for idx, h in enumerate(header):
                            if nm in h:
                                return idx
                    return None

                sev_i = col("severity", "sev")
                rule_i = col("rule", "check", "category", "tag", "name")
                loc_i = col("source location", "location", "file")
                msg_i = col("message", "description", "detail", "property name")
                for row in rows[1:]:
                    if not any(c.strip() for c in row):
                        continue
                    raw_sev = (row[sev_i].strip().lower()
                               if sev_i is not None and sev_i < len(row) else "")
                    sev = _SEV_MAP.get(raw_sev, "Error" if raw_sev else "Error")
                    loc = (row[loc_i].strip() if loc_i is not None and loc_i < len(row) else "")
                    fmatch = re.match(r"(.+?)\s*:\s*(\d+)", loc)
                    file_ = fmatch.group(1).strip() if fmatch else loc
                    line_ = int(fmatch.group(2)) if fmatch else 0
                    findings.append({
                        "file": file_, "line": line_, "col": 0,
                        "rule": (row[rule_i].strip() if rule_i is not None and rule_i < len(row) else "superlint"),
                        "msg": (row[msg_i].strip() if msg_i is not None and msg_i < len(row) else ""),
                        "severity": sev,
                    })
            # non-violation blocks (properties summaries/details) are ignored for
            # the structural gate.
            continue
        i += 1
    return findings, None


def _parse_flat_csv(csv_text: str) -> tuple[list[dict] | None, str | None]:
    """Fallback: a flat single-table CSV with a severity/rule header."""
    try:
        reader = list(csvmod.reader(io.StringIO(csv_text)))
    except Exception as e:  # pragma: no cover
        return None, f"csv read error: {e}"
    if not reader:
        return None, "no rows"
    header = [h.strip().lower() for h in reader[0]]

    def col(*names):
        for nm in names:
            for idx, h in enumerate(header):
                if nm in h:
                    return idx
        return None

    sev_i = col("severity", "sev", "category")
    file_i = col("file", "source")
    line_i = col("line", "lineno")
    rule_i = col("rule", "check", "name", "id")
    msg_i = col("message", "description", "detail", "text")
    if sev_i is None and rule_i is None:
        return None, "unrecognized csv header"

    findings: list[dict] = []
    for row in reader[1:]:
        if not any(c.strip() for c in row):
            continue
        raw_sev = (row[sev_i].strip().lower() if sev_i is not None and sev_i < len(row) else "")
        sev = _SEV_MAP.get(raw_sev, "Error" if raw_sev else "Warning")
        findings.append({
            "file": (row[file_i].strip() if file_i is not None and file_i < len(row) else ""),
            "line": _to_int(row[line_i]) if line_i is not None and line_i < len(row) else 0,
            "col": 0,
            "rule": (row[rule_i].strip() if rule_i is not None and rule_i < len(row) else "superlint"),
            "msg": (row[msg_i].strip() if msg_i is not None and msg_i < len(row) else ""),
            "severity": sev,
        })
    return findings, None


def _to_int(s: str) -> int:
    m = re.search(r"\d+", s or "")
    return int(m.group(0)) if m else 0


def _parse_xrun(content: str) -> list[dict]:
    findings: list[dict] = []
    for line in content.splitlines():
        m = XRUN_DIAG.search(line)
        if not m:
            continue
        sev = {"E": "Error", "W": "Warning", "I": "Info"}[m.group("sev").upper()]
        findings.append({
            "file": m.group("file").strip(), "line": int(m.group("line")), "col": 0,
            "rule": m.group("rule"), "msg": m.group("msg").strip().rstrip(","),
            "severity": sev,
        })
    return findings


def _parse_slang(content: str) -> list[dict]:
    findings: list[dict] = []
    for line in content.splitlines():
        m = SLANG_DIAG.match(line.strip())
        if not m:
            continue
        sev = {"error": "Error", "warning": "Warning", "note": "Info"}[m.group("sev").lower()]
        findings.append({
            "file": m.group("file").strip(), "line": int(m.group("line")),
            "col": int(m.group("col")), "rule": m.group("rule") or "slang",
            "msg": m.group("msg").strip(), "severity": sev,
        })
    return findings

# PLACEHOLDER_MAIN_PARSE


def _read(p: str | None) -> str:
    return Path(p).read_text(errors="replace") if p and Path(p).is_file() else ""


def _summary_marker(summary: str, prefix: str) -> str | None:
    for line in summary.splitlines():
        if line.startswith(prefix):
            return line.split(":", 1)[1].strip() if ":" in line else ""
    return None


def _summary_marker_text(text: str, prefix: str) -> str | None:
    for line in text.splitlines():
        if prefix in line:
            return line.split(prefix, 1)[1].strip()
    return None


def _decide_jaspergold(summary: str, jg_text: str, meta: dict,
                       csv_text: str, csv_err: str | None) -> tuple[str, str | None, list[dict]]:
    """Return (typed_status, err_msg, findings) — fail-closed per §10.5."""
    top = (meta or {}).get("top_module")
    expected = (meta or {}).get("expected_files")

    # process evidence
    jg_exit = _summary_marker(summary, "JASPERGOLD_EXIT:")
    rc = _to_int(jg_exit) if jg_exit not in (None, "") else None
    if "LINT_TIMEOUT" in summary or "exit:124" in summary:
        return "tool_error", "jaspergold timed out", []
    if ("JASPERGOLD_SKIP" in summary or "JASPERGOLD_ENGINE_FAILED" in summary
            or "JASPERGOLD_SETUP_FAIL" in summary):
        return "tool_error", "jaspergold did not run (skip/setup-fail)", []
    if FATAL_SETUP.search(jg_text):
        return "tool_error", "jaspergold fatal setup/tool error in log", []
    if rc is not None and rc != 0:
        return "tool_error", f"jaspergold exit rc={rc}", []

    # completion evidence — markers
    if "BB_SUPERLINT_INIT_DONE" not in jg_text:
        return "tool_error", "no BB_SUPERLINT_INIT_DONE (deck never started)", []
    analyzed = _summary_marker_text(jg_text, "BB_ANALYZE_DONE:")
    if analyzed is None:
        return "tool_error", "no BB_ANALYZE_DONE marker (analyze failed)", []
    if expected is not None and _to_int(analyzed) != int(expected):
        return "partial", f"analyzed {analyzed} != expected {expected}", []
    if top and _summary_marker_text(jg_text, "BB_ELABORATE_DONE:") is None:
        return "fail", f"top '{top}' not elaborated", []
    if "BB_SUPERLINT_EXTRACT_DONE" not in jg_text:
        return "tool_error", "no BB_SUPERLINT_EXTRACT_DONE (extract failed)", []

    # report existence / non-empty
    if (meta or {}).get("csv_report") and not csv_text.strip():
        return "tool_error", "superlint CSV missing or empty", []
    if "BB_SUPERLINT_REPORT_DONE" not in jg_text:
        return "tool_error", "no BB_SUPERLINT_REPORT_DONE (report not written)", []

    # semantic evidence — parse findings from CSV (preferred) else text
    findings: list[dict] = []
    if csv_text.strip():
        parsed, err = parse_superlint_csv(csv_text)
        if err is not None:
            return "unknown", f"superlint report format unrecognized: {err}", []
        findings = parsed or []
    findings += _parse_jaspergold_text(jg_text)

    errors = [f for f in findings if f["severity"] == "Error"]
    if errors:
        return "fail", None, findings
    return "pass", None, findings


def _decide_xrun(summary: str, xr_text: str, meta: dict) -> tuple[str, str | None, list[dict]]:
    xr_exit = _summary_marker(summary, "XRUN_EXIT:")
    rc = _to_int(xr_exit) if xr_exit not in (None, "") else None
    if "LINT_TIMEOUT" in summary or "exit:124" in summary:
        return "tool_error", "xrun timed out", []
    if "XRUN_SKIP" in summary or "XRUN_ENGINE_FAILED" in summary:
        return "tool_error", "xrun did not run", []
    findings = _parse_xrun(xr_text)
    errors = [f for f in findings if f["severity"] == "Error"]
    if rc is not None and rc != 0 and not errors:
        if FATAL_SETUP.search(xr_text):
            return "tool_error", "xrun fatal setup/tool error", findings
        return "tool_error", f"xrun rc={rc} with no parseable diagnostics", findings
    if errors:
        return "fail", None, findings
    if rc == 0:
        return "pass", None, findings
    return "unknown", "xrun produced no trustworthy completion evidence", findings


def _decide_slang(summary: str, sl_text: str,
                  slang_findings: list[dict]) -> tuple[str, str | None, list[dict]]:
    if not sl_text or "SLANG_UNAVAILABLE" in summary or "SLANG_SKIP" in summary:
        return "tool_error", "engine=slang but slang produced no lint (unavailable)", []
    if not slang_findings and "Build succeeded" not in sl_text:
        return "unknown", "slang log non-empty but no diagnostics / no success banner", []
    errors = [f for f in slang_findings if f["severity"] == "Error"]
    if errors:
        return "fail", None, slang_findings
    return "pass", None, slang_findings


def parse_lint_logs(summary_log: str, jg_log: str | None, xrun_log: str | None,
                    slang_log: str | None = None, meta: dict | None = None,
                    csv_report: str | None = None) -> dict:
    summary = _read(summary_log)
    meta = meta or {}

    engine = _summary_marker(summary, "ENGINE_USED:") or None
    if engine == "":
        engine = None

    jg_text = _read(jg_log)
    xr_text = _read(xrun_log)
    sl_text = _read(slang_log)
    csv_path = csv_report or meta.get("csv_report")
    csv_text = _read(csv_path)
    _csv_findings, csv_err = (parse_superlint_csv(csv_text) if csv_text.strip() else (None, None))

    slang_findings = _parse_slang(sl_text) if sl_text else []
    slang_errors = [f for f in slang_findings if f["severity"] == "Error"]
    slang_warnings = [f for f in slang_findings if f["severity"] == "Warning"]
    slang_clean = len(slang_errors) == 0

    # ── Typed-status decision, per engine, fail-closed ──────────────────────
    if engine is None and "BOTH_ENGINES_FAILED" in summary:
        typed, err_msg, findings = "tool_error", "both engines failed / unavailable", []
    elif engine == "slang":
        typed, err_msg, findings = _decide_slang(summary, sl_text, slang_findings)
    elif engine == "jaspergold":
        typed, err_msg, findings = _decide_jaspergold(summary, jg_text, meta, csv_text, csv_err)
    elif engine == "xrun":
        typed, err_msg, findings = _decide_xrun(summary, xr_text, meta)
    elif engine is None:
        typed, err_msg, findings = "tool_error", "no engine ran (ENGINE_USED empty)", []
    else:
        typed, err_msg, findings = "unknown", f"unknown engine '{engine}'", []

    # de-dup findings
    seen, deduped = set(), []
    for f in findings:
        key = (f.get("file"), f.get("line"), f.get("rule"), f.get("msg"))
        if key in seen:
            continue
        seen.add(key)
        deduped.append(f)
    findings = deduped

    errors = [f for f in findings if f["severity"] == "Error"]
    warnings = [f for f in findings if f["severity"] == "Warning"]
    src_errors = [f for f in errors if _is_src(f["file"]) or not _is_tb(f["file"])]
    tb_errors = [f for f in errors if _is_tb(f["file"])]
    src_warnings = [f for f in warnings if _is_src(f["file"]) or not _is_tb(f["file"])]
    tb_warnings = [f for f in warnings if _is_tb(f["file"])]

    # ── Derive backward-compat booleans: ONLY a genuine pass is clean ───────
    is_pass = typed == "pass"
    src_clean = is_pass and len(src_errors) == 0
    tb_clean = is_pass and len(tb_errors) == 0
    clean = is_pass and src_clean and tb_clean
    legacy_status = "ok" if is_pass else "error"

    return {
        "typed_status": typed,
        "status": legacy_status,
        "error": err_msg,
        "engine": engine,
        "errors": errors,
        "warnings": warnings,
        "src_errors": src_errors,
        "tb_errors": tb_errors,
        "src_warnings": src_warnings,
        "tb_warnings": tb_warnings,
        "src_clean": src_clean,
        "tb_clean": tb_clean,
        "clean": clean,
        "error_count": len(errors),
        "warning_count": len(warnings),
        "expected_files": meta.get("expected_files"),
        "csv_report": csv_path,
        "slang_errors": slang_errors,
        "slang_warnings": slang_warnings,
        "slang_clean": slang_clean,
        "slang_engine": engine == "slang",
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary-log", required=True)
    ap.add_argument("--jg-log", default=None)
    ap.add_argument("--xrun-log", default=None)
    ap.add_argument("--slang-log", default=None)
    ap.add_argument("--meta", default=None, help="lint_meta_<stamp>.json sidecar")
    ap.add_argument("--csv-report", default=None)
    ap.add_argument("-o", "--out", required=True)
    args = ap.parse_args()

    sl = Path(args.summary_log)
    if args.slang_log is None and "lint_" in sl.name:
        cand = sl.with_name(sl.name.replace("lint_", "slang_lint_", 1))
        if cand != sl and cand.is_file():
            args.slang_log = str(cand)
    if args.jg_log is None and "lint_" in sl.name:
        cand = sl.with_name(sl.name.replace("lint_", "jg_lint_", 1))
        if cand != sl and cand.is_file():
            args.jg_log = str(cand)
    if args.xrun_log is None and "lint_" in sl.name:
        cand = sl.with_name(sl.name.replace("lint_", "xrun_lint_", 1))
        if cand != sl and cand.is_file():
            args.xrun_log = str(cand)

    meta = None
    if args.meta is None and "lint_" in sl.name:
        cand = sl.with_name(sl.name.replace("lint_", "lint_meta_", 1)).with_suffix(".json")
        if cand.is_file():
            args.meta = str(cand)
    if args.meta and Path(args.meta).is_file():
        meta = json.loads(Path(args.meta).read_text())

    report = parse_lint_logs(args.summary_log, args.jg_log, args.xrun_log,
                             args.slang_log, meta=meta, csv_report=args.csv_report)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["typed_status"] == "pass" else 1


if __name__ == "__main__":
    sys.exit(main())
