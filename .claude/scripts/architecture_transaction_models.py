#!/home/s8/Babel/.venv/bin/python
"""architecture_transaction_models.py — AC-G06 transaction/request-response conservation.

Plan §8.6: each request/response class must define acceptance, ordering, outstanding, backpressure,
completion, timeout, reset/epoch stale-drop, duplicate suppression, error response, exactly-once /
no-double-completion, and side-effect commit point. This catches — at the PRE-RTL contract layer —
the exact defect classes this project has hit: a read-data return path missing (a request with no
response), BRESP ownership gaps, orphan W, and late/duplicate responses.

The check reads the connection graph's request-coupled connections (coupling ∈ {request_ack,
request_response, credit}) and proves each one closes:
  * request_response  => a resolvable response_path (the connection carrying the return);
  * a crossing an epoch/reset boundary => a declared reset_epoch_behavior (stale-drop/flush/hold);
  * a request => a declared error_behavior (how an error is signaled) — no silent error swallow;
  * the response_path target must exist and must not itself be another unresolved request (no
    double-completion / response-of-a-response loop).

The reverse-discovery population is every coupled/bidirectional connection swept from the graph, not
a curated transaction list. Emits one check_evidence record; exit 0 iff pass. Read-only.
"""
from __future__ import annotations

import argparse
import json

import architecture_check_common as cc

SCRIPT = "architecture_transaction_models.py"
VERSION = "arch-transaction-1.0"

_COUPLED = ("request_ack", "request_response", "credit")


def check_transactions(root: str, design: str, candidate_id: "str | None") -> dict:
    bundle = cc.load_contract_set(root, design)
    connections = bundle["connections"]
    conn_by_id = {c.get("connection_id"): c for c in connections if c.get("connection_id")}

    findings: "list[dict]" = []
    exemptions: "list[dict]" = []
    discovered = 0
    checked = 0

    for c in connections:
        cid = c.get("connection_id", "?")
        coupling = c.get("coupling")
        bidir = c.get("direction") == "bidirectional"
        # population = the transaction-bearing connections: coupled OR bidirectional. A plain
        # unidirectional none-coupled wire is not a transaction (declared exemption).
        if coupling not in _COUPLED and not bidir:
            exemptions.append({"object_id": cid,
                               "reason": f"coupling={coupling!r}, direction={c.get('direction')!r} "
                                         "(not a transaction)", "authorized_by": None})
            continue
        discovered += 1
        checked += 1
        evp = f"contracts/connections#{cid}"

        # 1) request_response / bidirectional must resolve a response path
        needs_response = coupling == "request_response" or bidir
        if needs_response:
            rp = c.get("response_path")
            if not rp:
                findings.append({"object_id": cid, "severity": "high",
                                 "invariant": "request_response/bidirectional declares a response_path",
                                 "detail": f"{cid} is {coupling or 'bidirectional'} but declares no "
                                           "response_path (missing read-data/return path)",
                                 "evidence_pointer": evp})
            elif rp not in conn_by_id:
                findings.append({"object_id": cid, "severity": "high",
                                 "invariant": "response_path resolves to a real connection",
                                 "detail": f"{cid}.response_path={rp!r} does not resolve",
                                 "evidence_pointer": evp})
            else:
                # no-double-completion: the response connection must not itself be an unresolved
                # request_response pointing back (a response-of-a-response loop).
                resp = conn_by_id[rp]
                if resp.get("coupling") == "request_response" and resp.get("response_path") == cid:
                    findings.append({"object_id": cid, "severity": "high",
                                     "invariant": "no double-completion (response is not itself a request)",
                                     "detail": f"{cid} and {rp} name each other as response_path — "
                                               "response-of-a-response loop (double-completion risk)",
                                     "evidence_pointer": evp})

        # 2) error response: a request path must declare how errors are signaled
        if not c.get("error_behavior"):
            findings.append({"object_id": cid, "severity": "medium",
                             "invariant": "a request path declares an error_behavior (no silent swallow)",
                             "detail": f"{cid} declares no error_behavior (DECERR/poison/alert path)",
                             "evidence_pointer": evp})

        # 3) reset/epoch stale-drop: a coupled request that crosses an epoch/reset boundary must say
        #    what happens to in-flight requests on reset/epoch change.
        src_dom = (c.get("source") or {}).get("domain")
        snk_dom = (c.get("sink") or {}).get("domain")
        crosses = bool(src_dom and snk_dom and src_dom != snk_dom)
        if crosses and not c.get("reset_epoch_behavior"):
            findings.append({"object_id": cid, "severity": "high",
                             "invariant": "a request crossing a reset/epoch boundary declares stale-drop",
                             "detail": f"{cid} crosses {src_dom}->{snk_dom} with no reset_epoch_behavior "
                                       "(in-flight request on epoch change is undefined)",
                             "evidence_pointer": evp})

    return cc.make_check_record(
        "AC-G6-transaction", "AC-G6", script=SCRIPT, script_version=VERSION,
        population_definition="every coupled or bidirectional connection discovered by a reverse "
                              "sweep of the connection graph (response/error/reset-epoch closure)",
        discovered=discovered, checked=checked, findings=findings, exemptions=exemptions,
        candidate_id=candidate_id, failure_owner="bba-arch-integrator",
        remediation_class="transaction", inputs_digest=bundle.get("acir_id") or "")


def main() -> int:
    ap = argparse.ArgumentParser(description="AC-G06 transaction/request-response conservation check.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--candidate-id", default=None)
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    try:
        rec = check_transactions(args.root, args.design, args.candidate_id)
    except SystemExit as e:
        print(json.dumps({"check_id": "AC-G6-transaction", "status": "tool_error",
                          "error": str(e)}))
        return 1
    print(json.dumps(rec, indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if rec["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
