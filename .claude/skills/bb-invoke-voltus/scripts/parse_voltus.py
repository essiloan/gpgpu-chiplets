#!/home/s8/Babel/.venv/bin/python
"""parse_voltus.py — Phase 3: extract IR drop / current-density / power from Innovus reports.

Report phrasing varies; the parser unions the log + power/rail report files and tries several
regex variants for each metric. It never defaults EM violations to zero: missing EM evidence is
serialized as `em_violations: null`, which keeps the downstream PD gate from silently passing.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def grab(pattern: str, text: str, cast=float, default=None, flags=re.IGNORECASE):
    m = re.search(pattern, text, flags)
    return cast(m.group(1)) if m else default


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", required=True, choices=["static", "dynamic"])
    ap.add_argument("--activity-file", default=None, help="VCD/FSDB activity file — emits activity_source/coverage (Stage-0 §8.5)")
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    all_text = log
    report_paths: list[str] = []

    def add_report(p: Path) -> None:
        nonlocal all_text
        if p.is_file():
            report_paths.append(str(p))
            all_text += "\n" + p.read_text(errors="replace")

    for pattern in [
        f"power_{args.stamp}.rpt",
        f"power_{args.stamp}.txt",
        f"rail_*_{args.stamp}.rpt",
        f"rail_*_{args.stamp}.txt",
        f"em_{args.stamp}.rpt",   # compatibility with older generated runs
        f"em_{args.stamp}.txt",
    ]:
        for p in out_dir.glob(pattern):
            add_report(p)

    # Innovus `analyze_rail -output rail_<stamp>` can emit nested report files.
    for sub in out_dir.glob(f"rail_{args.stamp}*"):
        if sub.is_file():
            add_report(sub)
        elif sub.is_dir():
            for p in sub.rglob("*"):
                if p.is_file() and p.stat().st_size < 20 * 1024 * 1024:
                    add_report(p)

    # ── IR drop (worst, mV) ──
    # Rail-analysis / Voltus phrases: "worst IR drop: 12.3mV",
    # "Peak Drop = 0.0123 V", "Max Voltage Drop ..."
    ir_drop_mv = grab(r"worst[^0-9]{0,20}ir[^0-9]{0,20}drop[^0-9]*([\d.]+)\s*mv", all_text, float)
    if ir_drop_mv is None:
        v = grab(r"(?:peak|max(?:imum)?)\s*(?:voltage\s*)?drop[^0-9]*([\d.]+)\s*(v|mv)?", all_text, float)
        if v is not None:
            unit_m = re.search(r"(?:peak|max(?:imum)?)\s*(?:voltage\s*)?drop[^0-9]*[\d.]+\s*(mv|v)", all_text, re.IGNORECASE)
            unit = unit_m.group(1).lower() if unit_m else "mv"
            ir_drop_mv = v if unit == "mv" else v * 1000.0

    # ── EM violations ──
    em_violations = grab(r"em\s+violations?\s*[:=]\s*(\d+)", all_text, int)
    if em_violations is None:
        em_violations = grab(r"electromigration\s+violations?\s*[:=]\s*(\d+)", all_text, int)
    if em_violations is None:
        em_violations = grab(r"(?:jpeak|jrms|current\s+density)[^\n]{0,80}violations?\s*[:=]\s*(\d+)",
                             all_text, int)

    # ── Power breakdown (mW) ──
    def to_mw(val, unit):
        if val is None:
            return None
        u = (unit or "mw").lower()
        if u in ("w",):
            return val * 1000.0
        if u in ("nw",):
            return val / 1000.0
        if u in ("uw", "µw"):
            return val / 1000.0
        return val  # mW

    switching = None; internal = None; leakage = None; total = None
    for label, key in [("switching", "switching"), ("internal", "internal"),
                       ("leakage", "leakage"), ("total", "total")]:
        m = re.search(rf"{label}\s*(?:power)?\s*[:=]?\s*([\d.eE+-]+)\s*(mw|uw|nw|w)?",
                      all_text, re.IGNORECASE)
        if m:
            val = to_mw(float(m.group(1)), m.group(2))
            if key == "switching":
                switching = val
            elif key == "internal":
                internal = val
            elif key == "leakage":
                leakage = val
            elif key == "total":
                total = val

    # Final validity
    power_rpt = out_dir / f"power_{args.stamp}.txt"
    rail_reports = sorted(
        str(p) for p in out_dir.glob(f"rail_*_{args.stamp}.rpt") if p.is_file()
    )
    rail_dir_reports = sorted(
        str(p) for sub in out_dir.glob(f"rail_{args.stamp}*") if sub.is_dir()
        for p in sub.rglob("*") if p.is_file()
    )
    rail_evidence = bool(rail_reports or rail_dir_reports)
    ran_clean = "exit:0" in log
    valid = ran_clean and power_rpt.is_file() and rail_evidence

    error = None
    if not valid:
        low = log.lower()
        if "license" in low and ("fail" in low or "no such feature" in low):
            error = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log or "TIMEOUT" in log:
            error = "VOLTUS_TIMEOUT"
        elif args.mode == "dynamic" and "activity" in low and ("missing" in low or "not found" in low):
            error = "ACTIVITY_FILE_MISSING"
        elif not rail_evidence:
            error = "RAIL_REPORT_MISSING"
        else:
            err_lines = [l for l in log.splitlines() if re.search(r"\bERROR\b", l)]
            error = (" | ".join(err_lines[:3]) if err_lines else "rail analysis incomplete")

    # Stage-0 activity provenance (plan §8.5/§13.2). Static-only runs have no toggle activity —
    # that is a CLAIM_GAP on dynamic-power accuracy, not a clean pass. The release aggregator
    # surfaces a low activity_coverage_pct as a claim gap, never silently.
    activity_source = ("dynamic-file" if (args.mode == "dynamic" and args.activity_file)
                       else "static-no-activity")
    activity_coverage_pct = None
    if args.mode == "dynamic":
        m = re.search(r"(?:activity|toggle)\s*coverage[^0-9]*([\d.]+)\s*%?", all_text, re.IGNORECASE)
        if m:
            try:
                activity_coverage_pct = float(m.group(1))
            except ValueError:
                activity_coverage_pct = None

    result = {
        "valid": valid,
        "error": error,
        "mode": args.mode,
        "engine": "innovus_rail_analysis",
        "ir_drop_mv": ir_drop_mv,
        "em_violations": em_violations,
        "em_evidence_status": "parsed" if em_violations is not None else "unparsed",
        "activity_source": activity_source,
        "activity_coverage_pct": activity_coverage_pct,
        "power_mw": {
            "switching": switching,
            "internal": internal,
            "leakage": leakage,
            "total": total,
        },
        "report_path": str(power_rpt) if power_rpt.is_file() else None,
        "rail_report_paths": rail_reports + rail_dir_reports,
        "all_report_paths": sorted(set(report_paths)),
        "script_path": str(out_dir / f"voltus_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "stamp": args.stamp,
    }
    out = out_dir / f"voltus_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
