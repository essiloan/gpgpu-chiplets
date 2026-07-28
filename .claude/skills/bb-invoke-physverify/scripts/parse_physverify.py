#!/home/s8/Babel/.venv/bin/python
"""parse_physverify.py — Phase 3: tally DRC violations + connectivity/geometry status.

Reads the verify_drc / verifyConnectivity / verifyGeometry report files (Innovus output) and
the log; counts DRC violations and decides connectivity_ok / geometry_ok / clean. Writes
physverify_<stamp>.json.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def grab(pattern: str, text: str, cast=int, default=None, flags=re.IGNORECASE):
    m = re.search(pattern, text, flags)
    return cast(m.group(1)) if m else default


def count_drc_violations(text: str) -> int:
    """Innovus verify_drc writes one summary line; fall back to counting violation markers."""
    # "Total Coverage ... Violations: 12"  or  "Violations: 12"  or  "... 12 DRC violations"
    n = grab(r"(?:total\s+)?violations?\s*[:=]\s*(\d+)", text, int)
    if n is not None:
        return n
    n = grab(r"(\d+)\s+(?:drc\s+)?violations?\b", text, int)
    if n is not None:
        return n
    # Fall back: count lines that name a DRC class (spacing/width/short/area/via)
    markers = 0
    for line in text.splitlines():
        if re.search(r"\b(spacing|width|short|area|via|hole|notch|enclosure|off[- ]?grid)\b",
                     line, re.IGNORECASE) and re.search(r"\b(viol|error|fail)\w*", line, re.IGNORECASE):
            markers += 1
    return markers


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--deck", required=True, choices=["innovus", "pegasus", "calibre"])
    ap.add_argument("--mode", required=True, choices=["drc", "lvs"])
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    # Short-circuit: external-deck refusal from run_physverify.py
    if args.deck != "innovus":
        result = {
            "valid": False,
            "error": "DECK_BINARY_NOT_INSTALLED" if "DECK_BINARY" in log or "not on PATH" in log else None,
            "deck": args.deck,
            "mode": args.mode,
            "drc_violations": None,
            "connectivity_ok": False,
            "geometry_ok": False,
            "clean": False,
            "drc_report": None,
            "conn_report": None,
            "log_path": str(args.log),
            "stamp": args.stamp,
        }
        out = out_dir / f"physverify_{args.stamp}.json"
        out.write_text(json.dumps(result, indent=2))
        print(json.dumps(result, indent=2))
        return 1

    drc_rpt = out_dir / f"drc_{args.stamp}.rpt"
    conn_rpt = out_dir / f"conn_{args.stamp}.rpt"
    geom_rpt = out_dir / f"geom_{args.stamp}.rpt"

    drc_text = drc_rpt.read_text(errors="replace") if drc_rpt.is_file() else ""
    conn_text = conn_rpt.read_text(errors="replace") if conn_rpt.is_file() else ""
    geom_text = geom_rpt.read_text(errors="replace") if geom_rpt.is_file() else ""

    drc_violations = count_drc_violations(drc_text + "\n" + log)

    # Connectivity: Innovus prints "No connectivity violations" on success, or a count on failure.
    conn_low = conn_text.lower() + "\n" + log.lower()
    if "no connectivity violations" in conn_low or "connectivity.*0 violation" in conn_low:
        connectivity_ok = True
    else:
        n = grab(r"connectivity[^0-9]{0,30}violations?\s*[:=]?\s*(\d+)", conn_low, int)
        connectivity_ok = (n == 0) if n is not None else ("violations?" not in conn_low)

    # Geometry: same pattern.
    geom_low = geom_text.lower() + "\n" + log.lower()
    if "no geometry violations" in geom_low or "geometry.*0 violation" in geom_low:
        geometry_ok = True
    else:
        n = grab(r"geometry[^0-9]{0,30}violations?\s*[:=]?\s*(\d+)", geom_low, int)
        geometry_ok = (n == 0) if n is not None else ("violations?" not in geom_low)

    ran_clean = "exit:0" in log
    valid = ran_clean and drc_rpt.is_file()

    error = None
    if not valid:
        low = log.lower()
        if "license" in low and ("fail" in low or "no such feature" in low):
            error = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log or "TIMEOUT" in log:
            error = "PHYSVERIFY_TIMEOUT"
        else:
            err_lines = [l for l in log.splitlines() if re.search(r"\bERROR\b", l)]
            error = (" | ".join(err_lines[:3]) if err_lines
                     else "physical verification incomplete / reports missing")

    clean = bool(valid and drc_violations == 0 and connectivity_ok and geometry_ok)

    result = {
        "valid": valid,
        "error": error,
        "deck": args.deck,
        "mode": args.mode,
        "drc_violations": drc_violations,
        "connectivity_ok": connectivity_ok,
        "geometry_ok": geometry_ok,
        "clean": clean,
        "drc_report": str(drc_rpt) if drc_rpt.is_file() else None,
        "conn_report": str(conn_rpt) if conn_rpt.is_file() else None,
        "geom_report": str(geom_rpt) if geom_rpt.is_file() else None,
        "script_path": str(out_dir / f"physverify_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "stamp": args.stamp,
    }
    out = out_dir / f"physverify_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
