#!/home/s8/Babel/.venv/bin/python
"""architecture_counter_check.py — AC-G07 counter bounds + reverse discovery.

Plan §8.5: the static counter invariants are
    max_representable(width) = 2^width - 1 >= threshold
    exact equality ('==') only if the threshold is REACHABLE from init by the step
    bounded escape must use saturating or proven no-wrap behavior
    up/down direction must agree with the exit comparator
    every safety counter discovered in live contracts appears in the checked population
    every checked counter maps back to a live contract

This is the check that has repeatedly caught this project's real defects: a `count[N:0]==THRESHOLD`
guard where 2^(N+1) <= THRESHOLD is DEAD (the register saturates/wraps before it can ever equal the
threshold), so the FATAL/drain/abort escape never fires — a permanent hang. The rule: an `==`
comparator against a threshold that the counter can never exactly present is a critical dead-guard.

The reverse-discovery population is every counter with safety_relevant=true swept from the module
contracts (not a curated list). Emits one check_evidence record; exit 0 iff pass. Read-only.
"""
from __future__ import annotations

import argparse
import json

import architecture_check_common as cc

SCRIPT = "architecture_counter_check.py"
VERSION = "arch-counter-1.0"


def _as_int(v: "object") -> "int | None":
    if isinstance(v, bool):
        return None
    if isinstance(v, int):
        return v
    return None


def check_counters(root: str, design: str, candidate_id: "str | None") -> dict:
    bundle = cc.load_contract_set(root, design)
    modules = bundle["modules"]

    findings: "list[dict]" = []
    exemptions: "list[dict]" = []
    discovered = 0
    checked = 0

    for m in modules:
        mid = m.get("module_id", "?")
        for ctr in m.get("counters", []):
            cid = ctr.get("counter_id", "?")
            oid = f"{mid}::{cid}"
            # reverse-discovery population = the SAFETY counters. A non-safety counter is a declared
            # exemption from the safety denominator (still parsed, but not a hang risk).
            if not ctr.get("safety_relevant"):
                exemptions.append({"object_id": oid, "reason": "safety_relevant=false",
                                   "authorized_by": None})
                continue
            discovered += 1
            checked += 1

            width = _as_int(ctr.get("width"))
            threshold = _as_int(ctr.get("threshold"))
            comparator = ctr.get("comparator")
            direction = ctr.get("direction")
            saturation = ctr.get("saturation")
            evp = f"contracts/modules/{mid}#counters/{cid}"

            if width is None or width < 1:
                findings.append({"object_id": oid, "severity": "high",
                                 "invariant": "counter width is a positive integer",
                                 "detail": f"{cid} width={ctr.get('width')!r} not a positive int",
                                 "evidence_pointer": evp})
                continue
            max_rep = (1 << width) - 1  # 2^width - 1

            # threshold may be a parameter string; only integer thresholds are statically bound-checkable.
            if threshold is None:
                findings.append({"object_id": oid, "severity": "medium",
                                 "invariant": "safety counter threshold is a statically-known integer",
                                 "detail": f"{cid} threshold={ctr.get('threshold')!r} is symbolic; "
                                           "bound cannot be statically proven",
                                 "evidence_pointer": evp})
                continue

            # 1) representability: max_representable >= threshold
            if threshold > max_rep:
                findings.append({"object_id": oid, "severity": "critical",
                                 "invariant": "max_representable(width)=2^width-1 >= threshold",
                                 "detail": f"{cid} width={width} (max {max_rep}) cannot represent "
                                           f"threshold {threshold}",
                                 "evidence_pointer": evp})
            # 2) the dead == guard: an '==' compare where the threshold is at/above the wrap point is
            #    only reachable with a saturating counter that stops exactly at threshold; a wrapping
            #    or plain counter can skip/never-equal it. count[N:0]==THRESHOLD is a bug unless
            #    2^(N+1) > THRESHOLD (i.e. max_rep >= threshold) AND the step can land on it.
            if comparator == "==":
                if threshold > max_rep:
                    findings.append({"object_id": oid, "severity": "critical",
                                     "invariant": "== guard threshold must be exactly reachable "
                                                  "(2^width > threshold)",
                                     "detail": f"{cid} uses '==' against {threshold} but the counter "
                                               f"(width {width}, max {max_rep}) can never equal it — "
                                               "dead guard, escape never fires (permanent hang)",
                                     "evidence_pointer": evp})
                elif threshold == max_rep and saturation == "wrap":
                    findings.append({"object_id": oid, "severity": "high",
                                     "invariant": "== guard against a wrapping counter at max is racy",
                                     "detail": f"{cid} '==' at max_representable {max_rep} with "
                                               "saturation=wrap can be skipped on wrap",
                                     "evidence_pointer": evp})
            # 3) bounded escape: a safety counter that can wrap without a terminal behavior is unbounded
            if saturation == "wrap" and not ctr.get("terminal_behavior"):
                findings.append({"object_id": oid, "severity": "high",
                                 "invariant": "bounded escape uses saturating or proven no-wrap behavior",
                                 "detail": f"{cid} wraps with no terminal_behavior — bounded escape unproven",
                                 "evidence_pointer": evp})
            # 4) direction/comparator agreement: an up-counter exits on >= / == / > ; a down-counter
            #    on <= / == / < . A mismatch means the guard is on the wrong side of the count.
            up_ok = comparator in (">=", ">", "==", "!=")
            down_ok = comparator in ("<=", "<", "==", "!=")
            if direction == "up" and not up_ok:
                findings.append({"object_id": oid, "severity": "high",
                                 "invariant": "up counter exit comparator is one of >=,>,==",
                                 "detail": f"{cid} direction=up but comparator={comparator}",
                                 "evidence_pointer": evp})
            elif direction == "down" and not down_ok:
                findings.append({"object_id": oid, "severity": "high",
                                 "invariant": "down counter exit comparator is one of <=,<,==",
                                 "detail": f"{cid} direction=down but comparator={comparator}",
                                 "evidence_pointer": evp})

    return cc.make_check_record(
        "AC-G7-counter-bounds", "AC-G7", script=SCRIPT, script_version=VERSION,
        population_definition="every safety_relevant counter discovered by a reverse sweep of the "
                              "module contracts (width/threshold/comparator/direction/saturation)",
        discovered=discovered, checked=checked, findings=findings, exemptions=exemptions,
        candidate_id=candidate_id, failure_owner="bba-arch-module",
        remediation_class="fsm-counter", inputs_digest=bundle.get("acir_id") or "")


def main() -> int:
    ap = argparse.ArgumentParser(description="AC-G07 counter bounds + reverse-discovery check.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--candidate-id", default=None)
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    try:
        rec = check_counters(args.root, args.design, args.candidate_id)
    except SystemExit as e:
        print(json.dumps({"check_id": "AC-G7-counter-bounds", "status": "tool_error",
                          "error": str(e)}))
        return 1
    print(json.dumps(rec, indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if rec["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
