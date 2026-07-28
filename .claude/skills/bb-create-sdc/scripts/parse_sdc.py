#!/home/s8/Babel/.venv/bin/python
"""parse_sdc.py — Phase 3b: parse the Genus/Tempus SDC validation log.

Replaces the open-source OpenSTA grep. Both Genus and Tempus emit:
    Error:   <msg>           -> valid=false
    Warning: <msg>           -> reported, non-blocking

The log also carries a tail `exit:<rc>` marker and (from validate_sdc.py) the
`validator` engine name in the JSON envelope. We additionally count
create_clock / set_input_delay / set_output_delay / set_false_path /
set_multicycle_path / set_clock_groups lines in the SDC itself to populate
clocks / io_constraints / exceptions.

Fail-closed: if the log is empty / missing or shows neither Error: nor a
clean exit, valid=false.
"""
from __future__ import annotations
import argparse
import json
import re
import sys
from pathlib import Path

ERROR_RE = re.compile(r"^\s*(Error|ERROR)\b\s*:?", re.IGNORECASE)
WARN_RE = re.compile(r"^\s*(Warning|WARNING)\b\s*:?", re.IGNORECASE)

# SDC command counters — applied to the SDC file, not the log.
CLOCK_RE = re.compile(r"^\s*create_clock\b", re.MULTILINE)
INDELAY_RE = re.compile(r"^\s*set_input_delay\b", re.MULTILINE)
OUTDELAY_RE = re.compile(r"^\s*set_output_delay\b", re.MULTILINE)
FALSEPATH_RE = re.compile(r"^\s*set_false_path\b", re.MULTILINE)
MCYCLE_RE = re.compile(r"^\s*set_multicycle_path\b", re.MULTILINE)
CLKGRP_RE = re.compile(r"^\s*set_clock_groups\b", re.MULTILINE)


def _count(pattern: re.Pattern, text: str) -> int:
    return len(pattern.findall(text))


def parse_sdc(log_path: str, sdc_path: str | None, validator: str | None) -> dict:
    log_text = Path(log_path).read_text(errors="replace") if Path(log_path).is_file() else ""

    errors = [l for l in log_text.splitlines() if ERROR_RE.search(l)]
    warnings = [l for l in log_text.splitlines() if WARN_RE.search(l)]

    rc = None
    m = re.search(r"exit:(-?\d+)\s*$", log_text)
    if m:
        rc = int(m.group(1))

    # If the validator envelope could not find an engine, validate_sdc.py
    # writes error:SDC_VALIDATOR_UNAVAILABLE into the log.
    validator_unavailable = "SDC_VALIDATOR_UNAVAILABLE" in log_text

    valid = (not validator_unavailable
             and not errors
             and rc is not None
             and rc in (0,))

    error = None
    if validator_unavailable:
        error = "SDC_VALIDATOR_UNAVAILABLE"
    elif errors:
        error = " ; ".join(e.strip() for e in errors[:5])
    elif rc is None:
        error = "validation log has no exit marker (run incomplete)"
    elif rc != 0:
        error = f"validator exited {rc} without Error: line (check log)"

    clocks = io_constraints = exceptions = 0
    broad_wildcard_exceptions = 0
    if sdc_path and Path(sdc_path).is_file():
        sdc_text = Path(sdc_path).read_text(errors="replace")
        clocks = _count(CLOCK_RE, sdc_text)
        io_constraints = _count(INDELAY_RE, sdc_text) + _count(OUTDELAY_RE, sdc_text)
        exceptions = (_count(FALSEPATH_RE, sdc_text) + _count(MCYCLE_RE, sdc_text)
                      + _count(CLKGRP_RE, sdc_text))
        # Stage-0 (§4.13/§9.1): a broad-wildcard exception (e.g. set_false_path -from
        # [get_ports *]) over-constrains and hides real paths. Count them so the gate can
        # reject an SDC whose only exceptions are unowned wildcards.
        for line in sdc_text.splitlines():
            lstripped = line.strip()
            if (FALSEPATH_RE.match(lstripped) or MCYCLE_RE.match(lstripped)) and re.search(
                    r"get_(pins|ports|cells|clocks)\b\s*(\[[^\]]*\])?\s*\*", lstripped):
                broad_wildcard_exceptions += 1

    # Stage-0 (§9.1): syntax-valid is necessary but NOT sufficient. semantic_valid requires
    # at least one clock and zero broad-wildcard exceptions. object_match / unconstrained_path
    # counts need design-aware validation (Genus/Innovus object collection) — recorded null
    # here so the constraints worker / bb-audit-sdc-coverage can fill them; null is not 0.
    semantic_valid = valid and clocks > 0 and broad_wildcard_exceptions == 0

    return {
        "valid": valid,
        "error": error,
        "validator": validator,
        "semantic_valid": semantic_valid,
        "clocks": clocks,
        "io_constraints": io_constraints,
        "exceptions": exceptions,
        "broad_wildcard_exceptions": broad_wildcard_exceptions,
        "object_match": None,                 # filled by design-aware validation (Genus/Innovus)
        "unconstrained_path_count": None,     # filled by design-aware validation; null != 0
        "warnings": warnings[:20],
        "warning_count": len(warnings),
        "error_count": len(errors),
        "log_path": log_path,
        "sdc_path": sdc_path,
        "returncode": rc,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--sdc", default=None)
    ap.add_argument("--validator", default=None)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    report = parse_sdc(args.log, args.sdc, args.validator)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
