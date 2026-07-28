#!/home/s8/Babel/.venv/bin/python
"""parse_quantus.py — Phase 3: verify SPEF artifact + extract RC summary.

Checks the SPEF exists and has non-trivial size, then scans the extractRC report / log for
net/capacitance/resistance totals. Writes quantus_<stamp>.json.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
import re
from pathlib import Path


def _sha(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def grab(pattern: str, text: str, cast=float, default=None, flags=re.IGNORECASE):
    m = re.search(pattern, text, flags)
    return cast(m.group(1)) if m else default


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--corner", required=True)
    ap.add_argument("--qrc-tech-file", default=os.environ.get("BB_ASAP7_QRC_TECH_FILE"),
                    help="QRC techfile — hashed for parasitic_set_id dedup (Stage-0 §8.3)")
    ap.add_argument("--physical-checkpoint-sha", default=None,
                    help="content sha of the physical checkpoint this extraction ran on (Stage-0 §8.3)")
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    all_text = log
    for name in ["qrc", "rc_summary"]:
        for p in out_dir.glob(f"{name}_{args.stamp}.txt"):
            all_text += "\n" + p.read_text(errors="replace")

    spef = out_dir / f"{args.top_module}_{args.corner}.spef"
    spef_size = spef.stat().st_size if spef.is_file() else 0

    # RC summary numbers (Innovus report_rc / Quantus summary phrasing)
    net_count = grab(r"(?:total\s+)?nets?\s*[:=]\s*(\d+)", all_text, int)
    if net_count is None:
        net_count = grab(r"(\d+)\s+nets?\s+(?:extracted|processed)", all_text, int)
    total_caps_pf = grab(r"total\s+cap[^0-9]*([\d.eE+-]+)\s*(pf|nf|ff)?", all_text, float)
    if total_caps_pf is not None:
        m = re.search(r"total\s+cap[^0-9]*[\d.eE+-]+\s*(pf|nf|ff)", all_text, re.IGNORECASE)
        if m:
            u = m.group(1).lower()
            if u == "ff":
                total_caps_pf /= 1000.0
            elif u == "nf":
                total_caps_pf *= 1000.0
    total_res_kohm = grab(r"total\s+res[^0-9]*([\d.eE+-]+)\s*(kohm|ohm|mohm)?", all_text, float)
    if total_res_kohm is not None:
        m = re.search(r"total\s+res[^0-9]*[\d.eE+-]+\s*(kohm|ohm|mohm)", all_text, re.IGNORECASE)
        if m:
            u = m.group(1).lower()
            if u == "ohm":
                total_res_kohm /= 1000.0
            elif u == "mohm":
                total_res_kohm /= 1_000_000.0

    ran_clean = "exit:0" in log
    # SPEF must exist and be non-trivial — a <1KB SPEF means extraction produced nothing.
    valid = ran_clean and spef.is_file() and spef_size > 1024

    error = None
    if not valid:
        low = log.lower()
        if "license" in low and ("fail" in low or "no such feature" in low):
            error = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log or "TIMEOUT" in log:
            error = "QUANTUS_TIMEOUT"
        elif "qrc_tech_file" in low and ("not found" in low or "cannot" in low or "missing" in low):
            error = "QRC_TECH_FILE_MISSING"
        else:
            err_lines = [l for l in log.splitlines() if re.search(r"\bERROR\b", l)]
            if not valid and spef_size <= 1024 and spef.is_file():
                error = "extraction produced empty SPEF (check DEF/netlist)"
            else:
                error = (" | ".join(err_lines[:3]) if err_lines
                         else "Quantus extraction incomplete / SPEF missing")

    # Stage-0 parasitic-set identity (plan §3.5/§8.3/§4.10). The identity is the EXTRACTION
    # basis — QRC techfile + physical checkpoint + tool version + options — NOT the SPEF
    # bytes or the corner. So multiple SS/TT/FF views sharing one typ03 QRC techfile (the
    # current ASAP7 shape) map to ONE parasitic_set_id; the extraction worker records
    # corner_bindings, and timing/power reuse the set. The fan-in validator requires them to
    # consume exactly this id.
    qrc_hash = _sha(Path(args.qrc_tech_file)) if args.qrc_tech_file else None
    spef_sha = _sha(spef)
    pid_input = f"{qrc_hash}|{args.physical_checkpoint_sha}|quantus-via-innovus"
    parasitic_set_id = "rc-" + hashlib.sha256(pid_input.encode()).hexdigest()[:16]

    result = {
        "valid": valid,
        "error": error,
        "spef_path": str(spef) if spef.is_file() else None,
        "spef_size_bytes": spef_size,
        "spef_sha256": spef_sha,
        "qrc_techfile_hash": qrc_hash,
        "parasitic_set_id": parasitic_set_id,
        "rc_summary": {
            "net_count": net_count,
            "total_caps_pf": total_caps_pf,
            "total_res_kohm": total_res_kohm,
            "extraction_engine": "quantus-via-innovus",
            "effort": None,  # filled from log if present
        },
        "corner": args.corner,
        "report_path": str(out_dir / f"qrc_{args.stamp}.txt"),
        "script_path": str(out_dir / f"quantus_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "stamp": args.stamp,
    }
    eff = grab(r"effortLevel\s*=\s*(\w+)", log, str)
    result["rc_summary"]["effort"] = eff

    out = out_dir / f"quantus_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
