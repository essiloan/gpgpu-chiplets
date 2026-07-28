#!/home/s8/Babel/.venv/bin/python
"""eligibility_gate.py — governance gate for the coverage_eligibility_manifest.

PASS only if every exclusion item is:
  - point_type/synthesis_classification legal,
  - path matches the SOLE authorized target: dram_stack_blackbox.sv store_q.data/.check,
  - does NOT reference any protected control signal / product datapath / unauthorized module.

Rejects (FAIL) any exclusion touching M15 FSM/refresh/init timer/READY/FAILED/handshake,
M14 product control, M08/GPGPU datapath, or any other module.

Usage:
  eligibility_gate.py <manifest.json>            # gate the real manifest
  eligibility_gate.py --mutate-m15-ctrl <m>      # neg-test: inject M15 control reg -> must FAIL
  eligibility_gate.py --mutate-m08-dp <m>        # neg-test: inject M08 datapath   -> must FAIL
"""
import json, sys, re, copy, pathlib

# The ONLY authorized exclusion target.
AUTH_FILE = "dram_stack_blackbox.sv"
AUTH_MEMBERS = ("store_q[*].data", "store_q[*].check", "store_q.data", "store_q.check")

# Protected tokens: presence in an exclusion path => REJECT.
PROTECTED = ("bb_state", "ctrl_state", "refresh_overdue", "refresh_timer", "refresh_active",
             "refresh_debt", "refresh_block", "init_ctr", "cmd_ready", "handshake", "rvalid",
             "rtag", "status", "temp_warn", "temp_crit", "ue_count", "READY", "FAILED",
             "lat_valid", "lat_op", "lat_cnt", "queue_age",
             # product datapath / other modules
             "gpu", "gpgpu", "m08", "axi_", "tsv_cmd", "hipi", "dram_stack_controller",
             "dram_subsystem_wrap")

def check_item(it):
    reasons = []
    path = it.get("hierarchical_path", "")
    # must target the authorized file
    if AUTH_FILE not in path:
        reasons.append(f"exclusion path not in authorized file {AUTH_FILE}: {path}")
    # must name store_q data/check members
    if not any(m in path.replace(" ", "") for m in
               ("store_q[*].data", "store_q[*].check", "store_q.data", "store_q.check")):
        reasons.append(f"exclusion path is not store_q.data/.check: {path}")
    # must not reference any protected control/datapath token
    low = path.lower()
    for tok in PROTECTED:
        # allow the substring 'store_q' itself; only flag protected tokens
        if tok.lower() in low and tok.lower() not in ("store_q",):
            # dram_stack_controller / subsystem_wrap are protected files
            reasons.append(f"exclusion references PROTECTED token '{tok}': {path}")
    if it.get("synthesis_classification") != "non-synthesizable-behavioral-scaffolding":
        reasons.append(f"bad synthesis_classification: {it.get('synthesis_classification')}")
    return reasons

def gate(manifest):
    all_reasons = []
    if manifest.get("raw_retained") is not True:
        all_reasons.append("raw_retained must be true")
    for it in manifest.get("exclusions", []):
        all_reasons.extend(check_item(it))
    return (len(all_reasons) == 0), all_reasons

def main():
    args = sys.argv[1:]
    mutate = None
    if args and args[0].startswith("--mutate"):
        mutate = args[0]; path = args[1]
    else:
        path = args[0]
    manifest = json.loads(pathlib.Path(path).read_text())

    if mutate == "--mutate-m15-ctrl":
        manifest = copy.deepcopy(manifest)
        manifest["exclusions"].append({
            "hierarchical_path": "dram_stack_blackbox.sv::refresh_overdue_count_q",
            "point_type": "toggle", "count": 6, "reason": "MUTATION: illegal control-reg exclusion",
            "authority": "mutation", "synthesis_classification": "non-synthesizable-behavioral-scaffolding",
            "evidence_hash": "mutation"})
    elif mutate == "--mutate-m08-dp":
        manifest = copy.deepcopy(manifest)
        manifest["exclusions"].append({
            "hierarchical_path": "gpu_stub.sv::io_gpgpu_axi_wdata",
            "point_type": "toggle", "count": 1024, "reason": "MUTATION: illegal M08 datapath exclusion",
            "authority": "mutation", "synthesis_classification": "non-synthesizable-behavioral-scaffolding",
            "evidence_hash": "mutation"})

    ok, reasons = gate(manifest)
    result = {"pass": ok, "mutation": mutate, "reasons": reasons}
    print(json.dumps(result, indent=2))
    # For mutation runs, a PASS is a TEST FAILURE (the gate should have caught it).
    if mutate and ok:
        print("NEG-MUTATION FAILED: gate accepted an illegal exclusion!", file=sys.stderr)
        sys.exit(2)
    if mutate and not ok:
        print(f"NEG-MUTATION OK: gate correctly REJECTED {mutate}", file=sys.stderr)
        sys.exit(0)
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
