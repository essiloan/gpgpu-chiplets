#!/home/s8/Babel/.venv/bin/python
"""parse_sta.py — Phase 3: extract per-corner setup+hold WNS/TNS from the Innovus/Tempus STA log.

Stage-0 (synthesis refactor plan §4.3/S0-02): setup and hold are now proven INDEPENDENTLY per
view. The prior version concatenated setup_<corner>.rpt + hold_<corner>.rpt into one segment
and parsed only the FIRST WNS/TNS — so timing_met=true could never prove hold clean. This
version reads each report separately and emits:

  views[]: [{mode, corner, setup:{wns_ns,tns_ns,violating_paths,parse_ok},
                          hold :{wns_ns,tns_ns,violating_paths,parse_ok}}]

A missing/unparseable hold report makes that view's hold.parse_ok=False → the synth gate's
hold_separated check fails; a missing hold must NOT construct a 0-slack pass.

Also (S0-16/§4.22): native timing units are captured + normalized (ASAP7 ps → ns); an
unprovable unit fails closed (timing_unit_normalized=False). engine.actual=innovus-integrated
and stage_claim=pre-layout on this box (synth mode) — NOT routed signoff semantics.

Legacy-compat corners[] is still emitted (corner/wns_ns/tns_ns/timing_met) where timing_met
now requires BOTH setup and hold met; it additionally carries a `hold` sub-object.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def grab(pattern: str, text: str, cast=float, default=None):
    m = re.search(pattern, text)
    return cast(m.group(1)) if m else default


def extract_corner_metrics(text: str) -> tuple[float | None, float | None]:
    """Return (wns, tns) parsed from a corner's log segment + a single report file.

    Handles two report shapes:
      1. Innovus timeDesign summary table — both WNS/TNS values share one row UNDER the
         `WNS ... TNS ...` header line:
             WNS (ns)   TNS (ns)
             -0.42      -1.23
         So we match the header line + the next line and capture BOTH numbers in order.
      2. Tempus / report_timing single-path slack — `= -0.42 Slack (MET)` or
         `worst slack -0.42` (only WNS is reported per path; TNS may be absent).
    """
    m = re.search(r"WNS\b[^\n]*TNS[^\n]*\n\s*(-?[\d.]+)\s+(-?[\d.]+)", text)
    if m:
        return float(m.group(1)), float(m.group(2))
    wns = (
        grab(r"(-?[\d.]+)\s+Slack\b", text, float)
        or grab(r"worst\s+slack[^-\d+]{0,20}(-?[\d.]+)", text, float)
        or grab(r"WNS\b[^\n]*\n\s*(-?[\d.]+)", text, float)
    )
    tns = (
        grab(r"\btns\b[^-\d+]{0,20}(-?[\d.]+)", text, float)
        or grab(r"total\s+negative\s+slack[^-\d+]{0,20}(-?[\d.]+)", text, float)
        or grab(r"TNS\b[^\n]*\n\s*(-?[\d.]+)", text, float)
    )
    return wns, tns


def _detect_time_unit(text: str) -> tuple[str | None, bool]:
    """unit ∈ 'ps'|'ns'|None; proven=True if positively identified from a header. Catches the
    standard Innovus timeDesign table header `WNS (ns)   TNS (ns)` as well as `Slack (ps)`."""
    if re.search(r"(slack|wns|tns)\b[^\n]*\(\s*ps\s*\)|time_unit\s*[\":]\s*['\"]?1\s*ps|\bunit[:\s]+ps\b", text, re.I):
        return "ps", True
    if re.search(r"(slack|wns|tns)\b[^\n]*\(\s*ns\s*\)|\bunit[:\s]+ns\b", text, re.I):
        return "ns", True
    return None, False


def _to_ns(raw: float | None, unit: str | None) -> float | None:
    if raw is None:
        return None
    if unit == "ps":
        return raw / 1000.0
    if unit == "ns":
        return raw
    return None


def _parse_one(seg: str, unit: str | None, unit_proven: bool) -> dict:
    """Parse one report segment (setup OR hold) into {wns_ns,tns_ns,violating_paths,parse_ok}."""
    wns_raw, tns_raw = extract_corner_metrics(seg)
    wns = _to_ns(wns_raw, unit) if unit_proven else None
    tns = _to_ns(tns_raw, unit) if unit_proven else None
    parse_ok = (wns_raw is not None) and unit_proven
    return {"wns_ns": wns, "tns_ns": tns, "violating_paths": None, "parse_ok": parse_ok}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", default="synth", choices=["synth", "post_pd"])
    ap.add_argument("--engine", default="innovus", choices=["innovus", "tempus"])
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log_path = Path(args.log)
    log = log_path.read_text(errors="replace") if log_path.is_file() else ""
    reports_dir = out_dir / "timing_reports"

    # Unit detection over log + ALL report files (the WNS/TNS header lives in the reports,
    # not the bare log). Without this the unit would be unknown → fail-closed wns=None.
    header_text = log
    if reports_dir.is_dir():
        for rpt in reports_dir.glob("*.rpt"):
            header_text += "\n" + rpt.read_text(errors="replace")
    _unit, _unit_proven = _detect_time_unit(header_text)

    # Segment log on `=== CORNER <name> ===` markers
    sections = re.split(r"=== CORNER (\S+) ===", log)
    views: list[dict] = []
    corners_out: list[dict] = []
    for i in range(1, len(sections), 2):
        corner = sections[i]
        seg = sections[i + 1] if i + 1 < len(sections) else ""
        setup_rpt = reports_dir / f"setup_{corner}.rpt"
        hold_rpt = reports_dir / f"hold_{corner}.rpt"
        setup_seg = seg + ("\n" + setup_rpt.read_text(errors="replace") if setup_rpt.is_file() else "")
        hold_seg = seg + ("\n" + hold_rpt.read_text(errors="replace") if hold_rpt.is_file() else "")
        setup = _parse_one(setup_seg, _unit, _unit_proven)
        hold = _parse_one(hold_seg, _unit, _unit_proven)
        views.append({"mode": "functional", "corner": corner, "setup": setup, "hold": hold})
        setup_met = setup["parse_ok"] and (setup["wns_ns"] is not None and setup["wns_ns"] >= 0.0)
        hold_met = hold["parse_ok"] and (hold["wns_ns"] is not None and hold["wns_ns"] >= 0.0)
        corners_out.append({
            "corner": corner,
            "wns_ns": setup["wns_ns"],
            "tns_ns": setup["tns_ns"],
            "parse_ok": setup["parse_ok"],
            "timing_met": bool(setup_met and hold_met),
            "hold": hold,
        })

    # Fallback: no corner markers — single-corner parse over the whole log + reports
    if not views:
        all_text = log
        if reports_dir.is_dir():
            for rpt in reports_dir.glob("*.rpt"):
                all_text += "\n" + rpt.read_text(errors="replace")
        setup = _parse_one(all_text, _unit, _unit_proven)
        # hold: best-effort from a hold_*.rpt if present, else mark unparseable
        hold_rpt = next(reports_dir.glob("hold_*.rpt"), None) if reports_dir.is_dir() else None
        hold = _parse_one(hold_rpt.read_text(errors="replace"), _unit, _unit_proven) if hold_rpt else \
            {"wns_ns": None, "tns_ns": None, "violating_paths": None, "parse_ok": False}
        views.append({"mode": "functional", "corner": "default", "setup": setup, "hold": hold})
        setup_met = setup["parse_ok"] and (setup["wns_ns"] is not None and setup["wns_ns"] >= 0.0)
        hold_met = hold["parse_ok"] and (hold["wns_ns"] is not None and hold["wns_ns"] >= 0.0)
        corners_out.append({"corner": "default", "wns_ns": setup["wns_ns"], "tns_ns": setup["tns_ns"],
                            "parse_ok": setup["parse_ok"], "timing_met": bool(setup_met and hold_met),
                            "hold": hold})

    exit_code = grab(r"exit:(\d+)", log, int, default=-1)
    hold_complete = all(v["hold"]["parse_ok"] for v in views)

    # Fail-closed: any setup view unparseable → untrustworthy
    any_setup_fail = any(not v["setup"]["parse_ok"] for v in views)
    worst_setup_wns = min((v["setup"]["wns_ns"] for v in views if v["setup"]["wns_ns"] is not None), default=None)
    total_setup_tns = sum((v["setup"]["tns_ns"] or 0.0) for v in views)
    timing_met = all(c["timing_met"] for c in corners_out)
    valid = (exit_code == 0) and not any_setup_fail

    if any_setup_fail:
        error = "TIMING_PARSE_FAILED"
    elif "exit:124" in log or "TIMEOUT" in log:
        error = "TEMPUS_TIMEOUT"
    elif exit_code != 0:
        error = f"TEMPUS_EXIT_{exit_code}"
    elif not timing_met:
        error = f"TIMING_VIOLATED (worst setup WNS={worst_setup_wns})"
    else:
        error = None

    result = {
        "valid": valid,
        "timing_met": timing_met,
        "wns_ns": worst_setup_wns if worst_setup_wns is not None else 0.0,
        "tns_ns": total_setup_tns,
        "corners": corners_out,
        "views": views,                       # Stage-0: per-view setup+hold separation
        "hold_separated": hold_complete,       # Stage-0: every view has a parseable hold
        "timing_unit_native": _unit,
        "timing_unit_normalized": _unit_proven,
        "engine": args.engine,
        "engine_actual": "innovus-integrated" if args.engine == "innovus" else "tempus",
        "stage_claim": "pre-layout",
        "error": error,
        "log_path": str(log_path),
        "tcl_path": str(out_dir / (f"tempus_{args.stamp}.tcl" if args.engine == "tempus"
                                   else f"innovus_timing_{args.stamp}.tcl")),
        "stamp": args.stamp,
    }
    artifact = (out_dir / "timing_signoff.json") if args.mode == "post_pd" \
        else (out_dir / f"sta_{args.stamp}.json")
    result["artifact_path"] = str(artifact)
    artifact.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if (result["valid"] and result["timing_met"]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
