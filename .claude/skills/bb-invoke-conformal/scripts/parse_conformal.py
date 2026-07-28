#!/home/s8/Babel/.venv/bin/python
"""parse_conformal.py — Phase 3: determine equivalence from the Conformal log + reports.

Scans for `Equivalent` / `NON-EQUIVALENT` / compare-results phrases and counts compared /
non-equivalent / unmatched points. Finalizes `valid` and `match` and writes lec_<stamp>.json.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import re
from pathlib import Path


def _sha(path: str | None) -> str | None:
    if not path:
        return None
    p = Path(path)
    if not p.is_file():
        return None
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def grab(pattern: str, text: str, cast=int, default=None):
    m = re.search(pattern, text)
    return cast(m.group(1)) if m else default


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--golden-netlist", default=None, help="golden netlist — hashed into golden_netlist_hash (Stage-0 §13.2)")
    ap.add_argument("--revised-netlist", default=None, help="revised netlist — hashed into revised_netlist_hash (must equal implementation.postroute_netlist_hash at fan-in)")
    ap.add_argument("--blackbox-list", default=None, help="blackbox manifest file — hashed into blackbox_manifest_hash")
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log = Path(args.log).read_text(errors="replace") if Path(args.log).is_file() else ""

    # Aggregate the verification + compare_data + unmatched reports (Conformal writes separate
    # files; parse the union so version-specific phrasing differences don't hide a mismatch).
    all_text = log
    for name in ["verification", "compare_data", "statistics", "unmatched", "analyzed", "lec"]:
        for p in out_dir.glob(f"{name}_{args.stamp}.txt"):
            all_text += "\n" + p.read_text(errors="replace")

    # Conformal emits compare-PROGRESS lines during `compare`, e.g.
    #   "// 100% Comparing 1 out of 1 points, 0 Non-equivalent"
    # Those are NOT verdicts: every one carries a "Non-equivalent" token (with whatever running
    # count) and a "100%" that the loose fallback regexes below would otherwise mis-read as the
    # equivalent-point count, and the banner scan would mis-flag as a NON-EQUIVALENT verdict.
    # Strip progress lines before any counting / banner detection so a clean run is not
    # false-flagged. (This bug was latent while the A2 license block prevented LEC from running.)
    counting_lines = [
        l for l in all_text.splitlines()
        if not re.search(r"\d+%\s*Comparing\s+\d+\s+out\s+of", l, re.IGNORECASE)]
    counting_text = "\n".join(counting_lines)

    # Compared-point accounting. The compare-data / statistics reports print a verdict table row
    # whose first token is exactly `Equivalent` or `Non-equivalent` followed by counts:
    #   "Equivalent           1         1"   (clean)  or  "Non-equivalent       1         1" (mismatch)
    # Anchoring on the first token (re.match) avoids two traps that substring regexes hit here:
    # the report spells it lowercase "Non-equivalent", and "Equivalent" is a substring of
    # "Non-equivalent". Case-insensitive + anchored first-token match resolves both.
    equivalent_pts = 0
    non_equivalent_pts = 0
    for line in counting_text.splitlines():
        m = re.match(r"\s*(Equivalent|Non-equivalent)\s+(\d+)", line, re.IGNORECASE)
        if not m:
            continue
        if m.group(1).lower() == "equivalent":
            equivalent_pts = max(equivalent_pts, int(m.group(2)))
        else:
            non_equivalent_pts = max(non_equivalent_pts, int(m.group(2)))
    # Fallbacks for phrasings that lack the verdict row (e.g. only "Equivalent Points: N" summary).
    if equivalent_pts == 0:
        equivalent_pts = grab(r"Equivalent\s+Points\s*[:=]?\s*(\d+)", counting_text, int) or 0
    if non_equivalent_pts == 0:
        non_equivalent_pts = grab(r"(?i)Non[- ]Equivalent\s+Points\s*[:=]?\s*(\d+)", counting_text, int) or 0
    # Unmatched / aborted points are a separate red flag even if compare reports 0 non-equiv
    unmatched_pts = grab(r"Unmatched\s+Points\s*[:=]?\s*(\d+)", counting_text, int) \
        or grab(r"unmatched[^0-9]{0,40}(\d+)", counting_text, int) \
        or 0

    # Headline verdict. The bare substring "NON-EQUIVALENT" is NOT reliable on its own: Conformal
    # always prints the section header "Non-Equivalent Points: 0" even on a clean run. So a real
    # mismatch is signalled EITHER by a non-zero count OR by a standalone verdict banner line
    # ("NON-EQUIVALENT") that is NOT the "Points:" summary header. Counting lines already had the
    # compare-progress noise stripped above.
    has_neq_banner = any(
        re.search(r"\bNON-EQUIVALENT\b(?!\s+Points)", line, re.IGNORECASE)
        for line in counting_lines)
    is_non_equivalent = (non_equivalent_pts > 0) or has_neq_banner
    is_equivalent = ("Equivalent" in counting_text) and not is_non_equivalent

    # Discrepancy evidence: collect any line that names a non-equivalent / unmatched point.
    # Skip benign summary headers that name a 0 count (e.g. "Non-Equivalent Points: 0").
    discrepancies = []
    for line in all_text.splitlines():
        if not re.search(r"(NON-EQUIVALENT|Unmatched|Aborted|diff|not compared)",
                         line, re.IGNORECASE):
            continue
        if re.search(r"(points?|violations?)\s*[:=]?\s*0\b", line, re.IGNORECASE):
            continue
        if len(line.strip()) > 3:
            discrepancies.append(line.strip())
        if len(discrepancies) >= 20:
            break

    report_path = out_dir / f"lec_{args.stamp}.txt"
    do_path = out_dir / f"lec_{args.stamp}.do"

    # Final validity. A NON-EQUIVALENT result makes Conformal exit non-zero (commonly rc=18) but
    # it still writes a full report — that is a COMPLETE, valid run whose verdict is "mismatch",
    # NOT an incomplete/crashed run. Only license-failure / timeout / missing-report count as
    # genuinely invalid. (Tying valid to rc==0, as before, mis-labelled a real mismatch as
    # "LEC incomplete" and sent the guru retrying the tool instead of fixing the design.)
    ran_clean = "exit:0" in log
    low = log.lower()
    license_failed = "license" in low and ("fail" in low or "no such feature" in low)
    timed_out = "exit:124" in log or "TIMEOUT" in log
    report_present = report_path.is_file()
    valid = report_present and not license_failed and not timed_out

    error = None
    if license_failed:
        error = "LICENSE_CHECKOUT_FAILED"
    elif timed_out:
        error = "CONFORMAL_TIMEOUT"
    elif not report_present:
        error = "LEC_RUN_FAILED_NO_REPORT"
    elif is_non_equivalent or non_equivalent_pts > 0:
        error = "LEC_NON_EQUIVALENT"
    elif not ran_clean:
        # Report present and apparently equivalent, but lec exited non-zero — investigate.
        err_lines = [l for l in log.splitlines() if re.search(r"\bERROR\b", l)]
        error = (" | ".join(err_lines[:3]) if err_lines else "LEC_UNCLEAN_EXIT")

    # match requires a valid run AND equivalence AND no non-equivalent points AND no unmatched.
    match = bool(valid and is_equivalent and not is_non_equivalent
                 and non_equivalent_pts == 0 and unmatched_pts == 0)

    # Stage-0 structured failure subtype + provenance hashes (plan §13.2). The subtype tells
    # the LEC worker's sole-owner routing: setup/modeling/blackbox issues are NOT retried as
    # tool failures; true logic mismatch goes to implementation.
    if not valid:
        failure_subtype = None
    elif license_failed:
        failure_subtype = None
    elif unmatched_pts > 0 and any("black" in d.lower() or "box" in d.lower() for d in discrepancies):
        failure_subtype = "blackbox_undeclared"
    elif not match and "unmatched" in " ".join(discrepancies).lower():
        failure_subtype = "setup_modeling_mismatch"
    elif is_non_equivalent or non_equivalent_pts > 0:
        failure_subtype = "true_logic_mismatch"
    else:
        failure_subtype = None

    result = {
        "valid": valid,
        "error": error,
        "match": match,
        "equivalent_points": equivalent_pts,
        "non_equivalent_points": non_equivalent_pts,
        "unmatched_points": unmatched_pts,
        "discrepancies": discrepancies,
        "golden_netlist_hash": _sha(args.golden_netlist),
        "revised_netlist_hash": _sha(args.revised_netlist),
        "blackbox_manifest_hash": _sha(args.blackbox_list),
        "failure_subtype": failure_subtype,
        "report_path": str(report_path) if report_path.is_file() else None,
        "script_path": str(do_path) if do_path.is_file() else None,
        "log_path": str(args.log),
        "stamp": args.stamp,
    }
    out = out_dir / f"lec_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if (valid and match) else 1


if __name__ == "__main__":
    raise SystemExit(main())
