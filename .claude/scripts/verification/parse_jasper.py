#!/home/s8/Babel/.venv/bin/python
"""parse_jasper.py — parse one JasperGold formal run into a verification_formal_result.

FALSE-GREEN PREVENTED (§4.6/§5.5): the old invocation used `-worker_thread` (rejected by
live 2026.03) and a fresh-session `clear` that left "no design modules"; even a rc=0 run
could report nothing yet not block. This parser keeps "the run happened" (valid) strictly
DISTINCT from "the properties were proved" (formal_pass), and a must-prove property that is
NOT proven forces formal_pass=False.

§12.4 formal model — proven is distinct from:
  falsified (counterexample), undetermined (inconclusive/timeout), bounded (only proven to a
  depth), vacuous (trigger never fires), unreachable, disabled, not_run, tool_error.
Only `proven` (assert) / `covered` (cover) count as closed. Everything else NEVER counts as a
proof. Mirrors the Phase-A parse_jaspergold.py strictness + the verification_formal_result
schema enum. Conforms to verification_formal_result.schema.json.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# Status keyword → schema status. Order matters: falsified/cex beat proven if both appear.
_STATUS_MAP = [
    (r"\b(falsified|cex|counter[\s-]?example|fail(?:ed)?)\b", "falsified"),
    (r"\b(vacuous|vacuously)\b", "vacuous"),
    (r"\b(unreachable|dead)\b", "unreachable"),
    (r"\b(bounded|proven_bounded|bmc)\b", "bounded"),
    (r"\b(undetermined|inconclusive|unknown|explored|timeout|max_length)\b", "undetermined"),
    (r"\b(disabled|off)\b", "disabled"),
    (r"\b(covered)\b", "covered"),
    (r"\b(proven|proved)\b", "proven"),
]


def _classify_line(status_word: str) -> str | None:
    for pat, status in _STATUS_MAP:
        if re.search(pat, status_word, re.IGNORECASE):
            return status
    return None


def _run_completed(log: str, process_rc: int | None) -> tuple[bool, str | None]:
    """§15.4.9: rc=0 alone is not enough — the analyze/elaborate/prove sequence must have run.
    An invalid switch, no license, or no-design run is a tool_error, never an empty pass."""
    low = log.lower()
    if re.search(r"unrecognized switch|invalid option|illegal option", low):
        return False, "INVALID_OPTION"
    if "license" in low and ("fail" in low or "no such feature" in low or "denied" in low):
        return False, "LICENSE_CHECKOUT_FAILED"
    if re.search(r"no design modules are defined|no design loaded", low):
        return False, "NO_DESIGN"
    if re.search(r"\bexit:124\b|timeout", low):
        return False, "JG_TIMEOUT"
    if process_rc is not None and process_rc != 0:
        return False, f"JG_EXIT_{process_rc}"
    if process_rc is None and "exit:0" not in log and not re.search(r"jasper.*done|prove.*complete", low):
        return False, "NO_COMPLETION"
    return True, None


def parse_jasper(log_path: Path, partition_id: str, must_prove: list[str],
                 process_rc: int | None, extra_reports: list[Path]) -> dict:
    log = log_path.read_text(errors="replace") if log_path.is_file() else ""
    all_text = log
    for p in extra_reports:
        if p.is_file():
            all_text += "\n" + p.read_text(errors="replace")

    ran, run_error = _run_completed(log, process_rc)

    # ── per-property status parse ──
    # Two recognized report formats:
    #   (A) JasperGold results-table row (canonical for 2026.03 -batch):
    #         "[<idx>]   <hier.name>[:preconditionN]   <status>   <engine>   <bound>   <time>"
    #   (B) legacy bare "<name>  <status>" line.
    # A precondition sub-property (":preconditionN" suffix) is a cover built
    # into an assert; it MUST NOT override the parent assert's status.
    JASPER_TABLE_ROW_RE = re.compile(
        r"^\s*\[\d+\]\s+(?P<name>[A-Za-z_][\w.$\[\]:-]*)\s+"
        r"(?P<status>proven|proved|falsified|cex|unknown|undetermined|inconclusive|"
        r"covered|vacuous|unreachable|bounded|disabled|dead)\b",
        re.IGNORECASE,
    )
    LEGACY_NAME_STATUS_RE = re.compile(
        r"^\s*(?P<name>[A-Za-z_][\w.$\[\]:-]*)\s+"
        r"(?P<status>proven|proved|falsified|cex|unknown|undetermined|inconclusive|"
        r"covered|vacuous|unreachable|bounded|disabled)\b",
        re.IGNORECASE,
    )
    # Track engine + bound evidence per property (best-effort, parser-only).
    engine_by_name: dict[str, str] = {}
    bound_by_name: dict[str, str] = {}
    cex_ref_by_name: dict[str, str] = {}

    properties: list[dict] = []
    seen: set[str] = set()
    for line in all_text.splitlines():
        name = None
        status_word = None
        m = JASPER_TABLE_ROW_RE.match(line)
        if m:
            name = m.group("name")
            status_word = m.group("status")
            # Best-effort engine + bound extraction (tokens after the status word).
            tail = line[m.end():]
            toks = tail.split()
            if toks:
                engine_by_name.setdefault(name, toks[0])
                if len(toks) >= 2:
                    bound_by_name.setdefault(name, toks[1])
        else:
            m2 = LEGACY_NAME_STATUS_RE.match(line)
            if m2:
                name = m2.group("name")
                status_word = m2.group("status")
        if name is None:
            continue
        # Skip precondition sub-properties — they are covers of the parent assert
        # and would erroneously re-classify a falsified assert as a covered line.
        if ":precondition" in name:
            continue
        if name in seen:
            continue
        status = _classify_line(status_word)
        if status is None:
            continue
        seen.add(name)
        kind = "cover" if status == "covered" else "assert"
        # Strip any hierarchical prefix from the property_id so it matches the
        # manifest's bare name (e.g. "wp_launch_gate_fpv_top.LAUNCH_GATE_ENFORCEMENT"
        # -> "LAUNCH_GATE_ENFORCEMENT"). The SVA in the bind file declares the
        # assertion with the bare label; JasperGold prepends the instance path.
        bare = name.rsplit(".", 1)[-1]
        prop = {
            "property_id": bare,
            "kind": kind,
            "must_prove": bare in set(must_prove),
            "status": status,
        }
        if bare in engine_by_name.get(name, "") or name in engine_by_name:
            prop["engine"] = engine_by_name.get(name)
        if name in bound_by_name:
            bnd = bound_by_name[name]
            prop["bound"] = bnd
            if status == "falsified":
                # Reference into the source log for waveform extraction.
                prop["counterexample_ref"] = f"bound={bnd} engine={engine_by_name.get(name,'?')} (see log_path)"
        properties.append(prop)
        if status == "falsified":
            cex_ref_by_name[bare] = f"bound={bound_by_name.get(name)} engine={engine_by_name.get(name)}"

    # must-prove properties named in the manifest but never seen in the report ⇒ not_run
    # (a silent absence must NOT read as proven).
    seen_names = {p["property_id"] for p in properties}
    for mp in must_prove:
        if mp not in seen_names:
            properties.append({"property_id": mp, "kind": "assert",
                               "must_prove": True, "status": "not_run"})

    # ── formal_pass: every must-prove GOAL must reach its own terminal state; run completed ──
    # An assertion must-prove is satisfied by status 'proven'; a cover must-prove by 'covered'.
    # Counting only 'proven' would make a cover goal named in must_prove impossible to satisfy.
    must_prove_props = [p for p in properties if p["must_prove"]]
    must_prove_total = len(must_prove_props)

    def _mp_satisfied(p: dict) -> bool:
        return (p["kind"] == "cover" and p["status"] == "covered") or \
               (p["kind"] != "cover" and p["status"] == "proven")

    must_prove_proven = sum(1 for p in must_prove_props if _mp_satisfied(p))
    falsified = sum(1 for p in properties if p["status"] == "falsified")
    bounded = sum(1 for p in properties if p["status"] == "bounded")
    undetermined = sum(1 for p in properties if p["status"] == "undetermined")
    vacuous = sum(1 for p in properties if p["status"] == "vacuous")
    cover_total = sum(1 for p in properties if p["kind"] == "cover")
    cover_covered = sum(1 for p in properties if p["status"] == "covered")

    if not ran:
        proof_verdict = "tool_error"
        formal_pass = False
    elif must_prove_total > 0 and must_prove_proven < must_prove_total:
        proof_verdict = "falsified" if falsified else "undetermined"
        formal_pass = False
    elif falsified > 0:
        proof_verdict = "falsified"
        formal_pass = False
    elif must_prove_total == 0 and not any(p["status"] == "proven" for p in properties):
        # nothing to prove and nothing proven — an empty/vacuous run, NOT a pass (§5.5).
        proof_verdict = "no_properties"
        formal_pass = False
    else:
        proof_verdict = "proven"
        formal_pass = True

    # verification_formal_result-conformant document (additionalProperties:false).
    formal_result = {
        "schema_version": "1.0",
        "partition_id": partition_id,
        "properties": [
            {k: v for k, v in {
                "property_id": p["property_id"], "kind": p["kind"],
                "must_prove": p["must_prove"], "status": p["status"],
                "engine": p.get("engine"), "bound": p.get("bound"),
                "counterexample_ref": p.get("counterexample_ref"),
            }.items() if v is not None or k in ("property_id", "kind", "must_prove", "status")}
            for p in properties
        ],
    }

    return {
        "valid": ran,                      # did the JG run complete
        "error": run_error,
        "formal_pass": formal_pass,        # were all must-prove properties proved
        "proof_verdict": proof_verdict,
        "partition_id": partition_id,
        "metrics": {
            "must_prove_total": must_prove_total,
            "must_prove_proven": must_prove_proven,
            "cover_total": cover_total,
            "cover_covered": cover_covered,
            "undetermined": undetermined,
            "bounded": bounded,
            "vacuous": vacuous,
            "falsified": falsified,
        },
        "formal_result": formal_result,
        "log_path": str(log_path),
    }


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Parse a JasperGold formal run to a verification_formal_result; keep 'ran' "
                    "distinct from 'proved' and fail on any unproven must-prove property.")
    ap.add_argument("--log", required=True, help="JasperGold log path")
    ap.add_argument("--out", required=True, help="verification_formal_result JSON output path")
    ap.add_argument("--partition-id", required=True)
    ap.add_argument("--must-prove", action="append", default=[],
                    help="property id that MUST reach proven for signoff; repeatable")
    ap.add_argument("--process-rc", type=int, default=None,
                    help="real process rc from job_runner (authoritative)")
    ap.add_argument("--report", action="append", default=[],
                    help="additional properties/cov/summary report file to union; repeatable")
    args = ap.parse_args()

    result = parse_jasper(Path(args.log), args.partition_id, args.must_prove,
                          args.process_rc, [Path(p) for p in args.report])
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    # write the schema-conformant formal_result as the artifact; keep the rich verdict on stdout
    Path(args.out).write_text(json.dumps(result["formal_result"], indent=2))
    print(json.dumps({k: v for k, v in result.items() if k != "formal_result"}, indent=2))

    # exit 0 only when the run completed AND formal_pass; run-fail=1, ran-but-not-proved=2.
    if not result["valid"]:
        return 1
    return 0 if result["formal_pass"] else 2


if __name__ == "__main__":
    sys.exit(main())
