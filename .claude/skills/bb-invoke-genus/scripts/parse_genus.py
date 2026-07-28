#!/home/s8/Babel/.venv/bin/python
"""parse_genus.py — Phase 3: extract QoR from the Genus log + verify artifacts.

Regexes over genus_<stamp>.log + the area/timing/power reports → genus_<stamp>.json.
Finalizes `valid`: exit 0 AND netlist.v exists AND cell_count > 0.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import re
from pathlib import Path


def sha256_of(path) -> str | None:
    """Hex sha256 of a file, or None if missing. Used for synth_report outputs/inputs."""
    p = Path(path)
    if not p.is_file():
        return None
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def grab(pattern: str, text: str, cast=float, default=None, flags=0):
    m = re.search(pattern, text, flags)
    return cast(m.group(1)) if m else default


def _first(patterns, text, cast=float, flags=0):
    """First non-None grab() across patterns. Unlike `grab(a) or grab(b) or grab(c)`,
    this PRESERVES falsy-but-valid values — a met-at-0.0 WNS (`Slack:= 0.0`) or a
    zero TNS is returned, not silently dropped by Python's `or` short-circuit.
    (D6 fix: the old `or`-chain turned a met-timing run into wns=None → corners=[]
    → synth_report schema/gate failure.)"""
    for pat in patterns:
        v = grab(pat, text, cast, flags=flags)
        if v is not None:
            return v
    return None


def _detect_time_unit(text: str, cli_hint: str | None) -> tuple[str | None, bool]:
    """Return (unit, proven). Stage-0 unit fix (synthesis refactor plan §4.22/S0-16):
    ASAP7 NLDM Liberty declares time_unit '1ps'; the old parser wrote the native ps slack
    straight into wns_ns (a 1000× error). Unit is positively identified from the report
    header or the preflight manifest hint; if unprovable, the parser fails closed
    (timing_unit_normalized=False, wns_ns=None) rather than guessing from the `_ns` field
    name. unit ∈ 'ps' | 'ns' | None."""
    if re.search(r"slack\s*\(ps\)|time_unit\s*[\":]\s*['\"]?1\s*ps|\bunit[:\s]+ps\b", text, re.I):
        return "ps", True
    if re.search(r"slack\s*\(ns\)|\bunit[:\s]+ns\b", text, re.I):
        return "ns", True
    if cli_hint:
        h = cli_hint.strip().strip('"').lower()
        if "ps" in h and "ns" not in h:
            return "ps", True
        if "ns" in h:
            return "ns", True
    return None, False


def _to_ns(raw: float | None, unit: str | None) -> float | None:
    """Normalize a native slack to ns. ps → ÷1000. Unknown unit → None (fail-closed)."""
    if raw is None:
        return None
    if unit == "ps":
        return raw / 1000.0
    if unit == "ns":
        return raw
    return None


def _parse_power_native(all_text: str, out_dir: Path, stamp: str) -> dict:
    """Parse the native Genus report_power fields (Stage-0 / S0-11). The IMPLEMENTATION
    worker only parses + points; the POWER VERDICT belongs to bb-analyze-synth-power.
    Missing components stay None — never encoded as 0. Units captured separately."""
    internal = _first([r"internal\s+power[^\d-]*([\d.]+)", r"Number of total internal power[^\d]*([\d.]+)"], all_text, float)
    switching = _first([r"(?:net\s+)?switching\s+power[^\d-]*([\d.]+)", r"Number of net switching power[^\d]*([\d.]+)"], all_text, float)
    leakage = _first([r"(?:cell\s+)?leakage\s+power[^\d-]*([\d.]+)", r"Cell leakage power[^\d]*([\d.]+)"], all_text, float)
    total = _first([r"total\s+(?:dynamic\s+)?power[^\d-]*([\d.]+)", r"Total dynamic power[^\d]*([\d.]+)"], all_text, float)
    raw_unit = None
    um = re.search(r"power\s+unit\s*[:=]\s*['\"]?(\S+)", all_text, re.I) or re.search(r"\(mW\)|\(uW\)|\(W\)", all_text)
    if um:
        raw_unit = um.group(1) if um.group(0)[0].isalpha() else um.group(0).strip("()")
    pw_rpt = next(iter(out_dir.glob(f"power_{stamp}.rpt")), None)
    return {
        "path": str(pw_rpt) if pw_rpt else None,
        "sha256": sha256_of(pw_rpt) if pw_rpt else None,
        "internal_mw": internal, "switching_mw": switching,
        "leakage_mw": leakage, "total_mw": total,
        "raw_unit": raw_unit,
        "parse_status": "generated" if (pw_rpt or total is not None) else "missing",
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--design-name", default=None,
                    help="design slug; emitted into the fragment for synth_report assembly")
    ap.add_argument("--inputs", default=None,
                    help="comma-sep input paths (rtl/sdc) to hash into inputs[] for provenance")
    ap.add_argument("--time-unit", default="1ps",
                    help="native timing unit from synth_preflight pdk.time_unit (ASAP7 default 1ps). "
                         "Used to normalize native slack to ns (S0-16); report header overrides.")
    ap.add_argument("--build-id", default=None,
                    help="candidate_build_id (from synth_candidate.build-id) — provenance over the "
                         "RTL/SDC/lib/strategy input vector. Stage-0 candidate-report field.")
    ap.add_argument("--candidate-netlist-sha", default=None,
                    help="sha256 of the sealed logic candidate netlist (candidate_netlist_sha256).")
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    # Pull numbers from Genus log + report files (Genus phrases vary by version; try several)
    all_text = log
    for rpt in ["area", "timing", "power", "summary"]:
        for p in out_dir.glob(f"{rpt}_{args.stamp}.rpt"):
            all_text += "\n" + p.read_text(errors="replace")

    cell_count = _first([r"Number of cells:\s*(\d+)", r"cells\s*[:=]+\s*(\d+)"],
                        all_text, int) or 0
    area = _first([r"Chip area[^\d]*([\d.]+)", r"[Tt]otal area[^\d]*([\d.]+)"],
                  all_text, float) or 0.0
    # WNS/TNS: Genus report_timing prints "Slack:= <n>" — the separator is the literal
    # `:=`, so the pattern must accept one-or-more `:`/`=` (`[:=]+`), not a single char.
    # `_first` (not `or`) so a met-at-0.0 slack / zero TNS is kept (D6). Case-insensitive
    # (M1: old `worst` regex was case-sensitive). Native slack units (ps for ASAP7);
    # authoritative wns_ns comes from Tempus post-route.
    wns_raw = _first([r"slack\s*(?:\([^)]*\))?\s*[:=]+\s*(-?[\d.]+)",
                      r"\bwns\s*[:=]+\s*(-?[\d.]+)",
                      r"worst\s+slack\s*[:=]+\s*(-?[\d.]+)"],
                     all_text, float, flags=re.IGNORECASE)
    tns_raw = _first([r"total\s+negative\s+slack\s*[:=]+\s*(-?[\d.]+)",
                      r"\btns\s*[:=]+\s*(-?[\d.]+)"],
                     all_text, float, flags=re.IGNORECASE)
    # Stage-0 unit fix (S0-16/§4.22): capture NATIVE slack (ASAP7 ps) -> normalize to ns.
    # timing_unit_normalized True only when unit positively identified (header or preflight
    # hint); unprovable unit fails closed (wns_ns=None) rather than write ps into an _ns field.
    _unit, _unit_proven = _detect_time_unit(all_text, args.time_unit)
    timing_unit_native = _unit
    timing_unit_normalized = _unit_proven
    wns = _to_ns(wns_raw, _unit) if _unit_proven else None
    tns = _to_ns(tns_raw, _unit) if _unit_proven else None
    power_native = _parse_power_native(all_text, out_dir, args.stamp)

    # PLE: the renderer runs `catch {set_db ... enable_ple true} _bb_ple_rc; puts BB_PLE_STATUS $rc`
    # when PLE is requested. Tcl `catch` returns 0 on success, so BB_PLE_STATUS 0 = PLE engaged.
    # Surface it so bba-guru-synthesis can VERIFY PLE actually engaged (D7: the old prose claimed
    # "PLE forced ON" but the renderer is best-effort — a requested-but-failed PLE must not ship).
    ple_status_raw = re.search(r"BB_PLE_STATUS\s+(\S+)", all_text)
    ple_enabled = (ple_status_raw.group(1) == "0") if ple_status_raw else None

    warnings = [l for l in all_text.splitlines() if re.search(r"\b(WARN|Warning)\b", l)][:50]
    err_lines = [l for l in all_text.splitlines() if re.search(r"\bERROR\b", l)]

    netlist = out_dir / "netlist.v"
    sdf = out_dir / f"{args.top_module}.sdf"

    valid = ("exit:0" in log) and netlist.is_file() and cell_count > 0
    error = None
    if not valid:
        if "LICENSE_CHECKOUT_FAILED" in log or "license" in log.lower() and "fail" in log.lower():
            error = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log or "TIMEOUT" in log:
            error = "GENUS_TIMEOUT"
        else:
            error = (" | ".join(err_lines[:3]) if err_lines else "synthesis incomplete / netlist missing")

    # Synth-report-shaped fragment fields. Genus is single-corner (TT) at synth time;
    # multi-corner + cdc_clean + lec_match are assembled later by bba-guru-synthesis
    # (Tempus / JasperGold CDC / Conformal LEC). Fail-closed defaults (cdc/lec=false)
    # make the fragment gate-evaluable: the synth gate fails on cdc/lec until updated.
    timing_met = (wns is not None and wns >= 0)
    corners = [{"corner": "tt_0p77v_25c",
                "wns_ns": wns if wns is not None else 0.0,
                "tns_ns": tns if tns is not None else 0.0,
                "timing_met": timing_met}] if wns is not None else []
    outputs = []
    for p in (netlist, sdf):
        if p.is_file():
            outputs.append({"path": str(p), "sha256": sha256_of(p)})
    inputs_list = []
    if args.inputs:
        for ip in args.inputs.split(","):
            ip = ip.strip()
            if ip and Path(ip).is_file():
                inputs_list.append({"path": ip, "sha256": sha256_of(ip)})

    result = {
        "valid": valid,
        "error": error,
        "partial": True,  # assembler (bba-guru-synthesis) merges CDC/LEC/multi-corner
        "artifact_path": str(netlist) if netlist.is_file() else None,
        "sdf_path": str(sdf) if sdf.is_file() else None,
        "script_path": str(out_dir / f"genus_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "design_name": args.design_name,
        "top_module": args.top_module,
        "synth_engine": "genus",
        "ple_enabled": ple_enabled,  # True=engaged, False=requested-but-failed, None=not requested
        "timing_unit_native": timing_unit_native,
        "timing_unit_normalized": timing_unit_normalized,
        "wns_raw": wns_raw,  # native-value slack before ns normalization
        "tns_raw": tns_raw,
        "candidate_build_id": args.build_id,
        "candidate_netlist_sha256": args.candidate_netlist_sha,
        "power_native": power_native,  # native report pointer + parsed fields; VERDICT is the power worker's
        "cell_count": cell_count,
        "area_um2": area,
        "wns_ns": wns,   # None when unit unproven (fail-closed, S0-16) or no slack found
        "tns_ns": tns,
        "timing_met": timing_met,
        "corners": corners,
        "cdc_clean": False,      # fail-closed placeholder; set true after JasperGold CDC
        "lec_match": False,      # fail-closed placeholder; set true after Conformal LEC
        "iteration_count": 0,
        "outputs": outputs,
        "inputs": inputs_list,
        "warnings": warnings,
        "stamp": args.stamp,
    }
    out = out_dir / f"genus_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
