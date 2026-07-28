#!/home/s8/Babel/.venv/bin/python
"""parse_jaspergold.py — Phase 3: extract proof/CDC/lint results from the JasperGold log.

Scans for `proven` / `falsified` / `unknown` / `covered` / `CDC violation` / lint hits and
writes jg_<stamp>.json. JasperGold's per-property status phrases vary by report format; the
parser unions the log + every properties/cdc/lint/summary report file.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def grab(pattern: str, text: str, cast=int, default=0):
    m = re.search(pattern, text, re.IGNORECASE)
    return cast(m.group(1)) if m else default


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", required=True, choices=["property", "cdc", "lint"])
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    all_text = log
    for name in ["properties", "cov", "cdc", "lint", "proof", "summary"]:
        for p in out_dir.glob(f"{name}_{args.stamp}.txt"):
            all_text += "\n" + p.read_text(errors="replace")

    result: dict = {
        "valid": "exit:0" in log,
        "error": None,
        "mode": args.mode,
        "report_path": None,
        "script_path": str(out_dir / f"jg_{args.stamp}.tcl"),
        "log_path": str(args.log),
        "stamp": args.stamp,
    }

    if args.mode == "property":
        # Per-property tally. JasperGold lists one line per property with a status keyword.
        proven = []
        falsified = []
        unknown = []
        covered = []
        for line in all_text.splitlines():
            # Match lines like: "<prop_name>  proved" / "property_x  falsified" / "... unknown"
            m = re.match(r"\s*([A-Za-z_][\w.\[\]:-]*)\s+(proved|proven|falsified|unknown|covered|vacuous)\b",
                         line, re.IGNORECASE)
            if m:
                name_p = m.group(1)
                status = m.group(2).lower()
                if status in ("proved", "proven"):
                    proven.append(name_p)
                elif status == "falsified":
                    falsified.append(name_p)
                elif status == "unknown":
                    unknown.append(name_p)
                elif status == "covered":
                    covered.append(name_p)
                elif status == "vacuous":
                    # vacuous = proven but no trigger — flag as unknown for review
                    unknown.append(f"{name_p} (vacuous)")

        # Summary counts as fallback when per-line parse yields nothing
        proven_count = len(proven) or grab(r"proven\s*[:=]\s*(\d+)", all_text, int, 0)
        falsified_count = grab(r"falsified\s*[:=]\s*(\d+)", all_text, int, len(falsified))
        unknown_count = grab(r"unknown\s*[:=]\s*(\d+)", all_text, int, len(unknown))

        result.update({
            "proven_count": proven_count,
            "falsified_count": falsified_count,
            "unknown_count": unknown_count,
            "falsified": falsified,
            "unknown": unknown,
            "covered_count": len(covered),
            "cover_total": grab(r"cover(?:ed)?(?:\s+properties)?\s*[:=]?\s*(?:count\s*)?(\d+)",
                                all_text, int, len(covered)),
        })

    elif args.mode == "cdc":
        # CDC violations: lines naming a violation (mismatched / unsynchronized / reconvergent)
        violations = []
        for line in all_text.splitlines():
            if re.search(r"(violation|unsynchronized|missing\s+synchronizer|reconvergent|non-deterministic|multi-cycle)",
                         line, re.IGNORECASE):
                violations.append(line.strip())
            if len(violations) >= 100:
                break
        result.update({
            "cdc_violations": violations,
            "cdc_violation_count": grab(r"(?:cdc\s+)?violations?\s*[:=]\s*(\d+)", all_text, int,
                                        len(violations)),
        })

    else:  # lint
        lint_hits = [l for l in all_text.splitlines()
                     if re.search(r"(warning|error|info)\b.*\b(lint|stylistic|semantic)\b", l, re.IGNORECASE)]
        result.update({
            "lint_count": grab(r"(?:lint\s+)?(?:warnings?|errors?)\s*[:=]\s*(\d+)", all_text, int,
                               len(lint_hits)),
            "lint_hits": lint_hits[:50],
        })

    # Report path
    proof_rpt = out_dir / f"proof_{args.stamp}.txt"
    result["report_path"] = str(proof_rpt) if proof_rpt.is_file() else None

    # ── proof verdict (verification refactor §12.4 / NEG-007/008) ──
    # `valid` means the JG RUN completed (exit:0). It does NOT mean the properties passed.
    # A separate `proof_verdict` keeps a falsified/unknown/vacuous result from ever reading
    # as green: for the property mode, formal_pass is true ONLY when at least one property
    # was proven AND zero were falsified AND zero unknown (vacuous is folded into unknown by
    # the per-line tally above). `bounded`/`undetermined` also block. This mirrors the
    # verification_formal_result schema (proven distinct from bounded/undetermined/vacuous).
    if args.mode == "property":
        falsified_n = len(result.get("falsified", []))
        unknown_n = len(result.get("unknown", []))
        proven_n = result.get("proven_count", 0)
        # summary-count fallbacks (already folded into proven_count/falsified/unknown above)
        summary_falsified = grab(r"falsified\s*[:=]\s*(\d+)", all_text, int, 0)
        summary_unknown = grab(r"unknown\s*[:=]\s*(\d+)", all_text, int, 0)
        falsified_total = max(falsified_n, summary_falsified)
        unknown_total = max(unknown_n, summary_unknown)
        if falsified_total > 0:
            proof_verdict = "falsified"
        elif unknown_total > 0:
            proof_verdict = "unknown"
        elif proven_n > 0:
            proof_verdict = "proven"
        else:
            # exit:0 but no property verdicts parsed → NOT a pass (empty/vacuous run).
            proof_verdict = "no_properties"
        result["proof_verdict"] = proof_verdict
        result["formal_pass"] = (proof_verdict == "proven")
    elif args.mode == "cdc":
        result["formal_pass"] = (result.get("cdc_violation_count", 0) == 0)
    else:  # lint
        result["formal_pass"] = (result.get("lint_count", 0) == 0)

    # Error classification
    if not result["valid"]:
        low = log.lower()
        if "license" in low and ("fail" in low or "no such feature" in low):
            result["error"] = "LICENSE_CHECKOUT_FAILED"
        elif "exit:124" in log or "TIMEOUT" in log:
            result["error"] = "JG_TIMEOUT"
        else:
            err_lines = [l for l in log.splitlines() if re.search(r"\bERROR\b", l)]
            result["error"] = (" | ".join(err_lines[:3]) if err_lines
                               else "JasperGold incomplete")

    out = out_dir / f"jg_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))

    # Exit code encodes BOTH run health and proof verdict:
    #   run failed (valid=False)         → 1  (LICENSE / TIMEOUT / incomplete)
    #   run ok but proof not clean       → 2  (falsified / unknown / vacuous / no_properties)
    #   run ok and formal_pass           → 0
    # A caller that only cares about "did JG run" checks valid; a caller gating on the PROOF
    # (bba-guru-verification formal stage) checks formal_pass / proof_verdict. This is what
    # stops a falsified property from ever reading as green (NEG-007/008).
    if not result["valid"]:
        return 1
    return 0 if result.get("formal_pass") else 2


if __name__ == "__main__":
    raise SystemExit(main())
