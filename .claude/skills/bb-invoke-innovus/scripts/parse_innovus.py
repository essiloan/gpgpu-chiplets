#!/home/s8/Babel/.venv/bin/python
"""parse_innovus.py — Phase 3: extract PPA + DRC from the Innovus log + verify artifacts.

Regexes over innovus_<stamp>.log + the drc/setup/hold/area reports → innovus_<stamp>.json.

Stage-0 refactor: `valid` is now ACTION-AWARE. The old hard-coded `exit:0 AND .enc AND .def
AND .gds` made every subset action (place / verify_drc / extract / floorplan) report invalid
even on a clean exit 0 because they don't produce a GDS (refactor plan §4.2/P0). Each action
now declares only the artifacts it actually produces; validity requires exactly those.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path

# Canonical corners (asap7_cadence_corners.md). Also auto-discovered from the log so a
# subset-corner run still reports whatever was actually timed.
KNOWN_CORNERS = ["ss_0p72v_100c", "tt_0p77v_25c", "ff_0p88v_m40c"]

# Stage-0 action → required-output kinds. Actions not listed produce no discrete artifact
# (their evidence lives in the .rpt reports, captured separately). The legacy monolithic
# action set (defout+save_checkpoint+streamout) requires enc+def+gds — same as the old
# hard-coded conjunction, so the monolithic flow's validity is unchanged. Subset actions
# (floorplan/extract/physverify) are now valid without a GDS. See plan §13.3.
ACTION_REQUIRED = {
    "save_checkpoint":         ["enc"],
    "defout":                  ["def"],
    "streamout":               ["gds"],
    "write_postroute_netlist": ["postroute_netlist"],
}
LEGACY_DEFAULT_ACTIONS = ["init", "floorplan", "place", "cts", "route", "opt", "extract",
                          "defout", "save_checkpoint", "streamout", "verify_drc"]


def grab(pattern: str, text: str, cast=float, default=None):
    m = re.search(pattern, text, re.IGNORECASE)
    return cast(m.group(1)) if m else default


def grab_all_int(pattern: str, text: str) -> list[int]:
    return [int(m) for m in re.findall(pattern, text, re.IGNORECASE)]


def parse_per_corner_wns(text: str) -> tuple[dict, dict]:
    """Walk the log left-to-right, tracking the current 'Corner <name>' header and binding
    each subsequent Setup/Hold WNS line to it. Robust to Innovus's varying table phrasing."""
    setup, hold = {}, {}
    current = None
    corner_re = re.compile(r"^\s*Corner\s*:?\s+([A-Za-z0-9_.\-]+)", re.MULTILINE)
    wns_setup_re = re.compile(r"Setup\s+WNS[^0-9\-]*(-?[\d.]+)", re.IGNORECASE)
    wns_hold_re = re.compile(r"Hold\s+WNS[^0-9\-]*(-?[\d.]+)", re.IGNORECASE)

    # Token stream: corner headers + WNS lines, in order of appearance.
    tokens = []
    for m in corner_re.finditer(text):
        tokens.append((m.start(), "corner", m.group(1)))
    for m in wns_setup_re.finditer(text):
        tokens.append((m.start(), "setup", float(m.group(1))))
    for m in wns_hold_re.finditer(text):
        tokens.append((m.start(), "hold", float(m.group(1))))
    tokens.sort(key=lambda t: t[0])

    for _, kind, val in tokens:
        if kind == "corner":
            current = val
        elif kind == "setup" and current is not None:
            setup[current] = val
        elif kind == "hold" and current is not None:
            hold[current] = val
    return setup, hold


def parse_drc(text: str) -> int:
    """DRC violation count from verify_drc / timeDesign. Take the worst (max) found."""
    patterns = [
        r"Total number of violations[^0-9]*(\d+)",
        r"Total Coverage-violated[^0-9]*(\d+)",
        r"Number of violations[^0-9]*(\d+)",
        r"Total violations[^0-9]*(\d+)",
        r"violation count[^0-9]*(\d+)",
    ]
    vals = []
    for p in patterns:
        vals += grab_all_int(p, text)
    return max(vals) if vals else 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--gds-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--action", default=",".join(LEGACY_DEFAULT_ACTIONS),
                    help="comma-separated actions rendered for this run (action-aware validity)")
    args = ap.parse_args()
    actions = [a.strip() for a in args.action.split(",") if a.strip()]

    out_dir = Path(args.out_dir)
    gds_dir = Path(args.gds_dir)
    log_text = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    # Merge all phase reports into the search corpus (Innovus writes timing/area/DRC to .rpt).
    all_text = log_text
    for rpt in out_dir.glob(f"*_{args.stamp}.rpt"):
        all_text += "\n" + rpt.read_text(errors="replace")

    # ── Timing per corner ──
    setup_wns, hold_wns = parse_per_corner_wns(all_text)

    # ── DRC ──
    drc = parse_drc(all_text)

    # ── Area / density (reportArea phrases vary by version — try several) ──
    area = grab(r"Total (?:core )?area[^0-9]*([\d.]+)", all_text, float) \
        or grab(r"Total area[^0-9]*([\d.]+)", all_text, float) \
        or grab(r"Chip area[^0-9]*([\d.]+)", all_text, float) \
        or 0.0
    density = grab(r"(?:Core utilization|Density|Utilization)[^0-9]*([\d.]+)", all_text, float)

    # ── Artifacts ──
    enc = out_dir / f"{args.design_name}.enc"
    defe = out_dir / f"{args.design_name}.def"
    gds = gds_dir / f"{args.design_name}.gds"
    gds_size = gds.stat().st_size if gds.is_file() else 0

    warnings = [l for l in all_text.splitlines() if re.search(r"\b(WARN|Warning)\b", l)][:50]
    err_lines = [l for l in all_text.splitlines() if re.search(r"\bERROR\b", l)]

    # Action-aware validity (Stage-0 P0 fix). A process exit 0 only proves the Tcl didn't
    # throw — it does NOT prove every requested action's artifact landed. Check each
    # requested action's declared outputs and record per-action status (plan §13.3).
    artifact_kinds = {
        "enc": enc.is_dir(),
        "def": defe.is_file(),
        "gds": gds.is_file() and gds_size > 0,
        "postroute_netlist": (out_dir / f"{args.design_name}_postroute.v").is_file(),
    }
    per_action_status = {}
    missing_for_valid = []
    for a in actions:
        req = ACTION_REQUIRED.get(a, [])
        present = [k for k in req if artifact_kinds.get(k)]
        ok = len(present) == len(req)
        per_action_status[a] = {"pass": ok, "required": req, "present": present}
        if not ok:
            missing_for_valid.append(f"{a}(needs {req}, got {present})")
    valid = ("exit:0" in log_text) and not missing_for_valid
    error = None
    if not valid:
        low = log_text.lower()
        if "checking out license" in low and "license checkout complete" not in low \
                or "no license" in low or "license error" in low:
            error = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log_text or "TIMEOUT" in log_text:
            error = "INNOVUS_TIMEOUT"
        elif missing_for_valid:
            error = "missing action outputs: " + "; ".join(missing_for_valid)
        else:
            error = (" | ".join(err_lines[:3]) if err_lines
                     else "P&R incomplete / no exit:0 marker")

    result = {
        "valid": valid,
        "error": error,
        "artifact_path": str(enc) if enc.is_dir() else None,
        "def_path": str(defe) if defe.is_file() else None,
        "gds_path": str(gds) if gds.is_file() else None,
        "gds_size_bytes": gds_size,
        "postroute_netlist_path": str(out_dir / f"{args.design_name}_postroute.v")
            if (out_dir / f"{args.design_name}_postroute.v").is_file() else None,
        "requested_actions": actions,
        "per_action_status": per_action_status,
        "script_path": str(out_dir / f"innovus_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "drc_violations": drc,
        "wns_ns": setup_wns,
        "hold_wns_ns": hold_wns,
        "area_um2": area,
        "density": density,
        "warnings": warnings,
        "stamp": args.stamp,
    }
    out = out_dir / f"innovus_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
