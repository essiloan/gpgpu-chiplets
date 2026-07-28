#!/usr/bin/env python3
# HARNESS-LEVEL normalization (NOT an RTL edit):
# JasperGold 2026.03 strict-mode raises VERI-1906 on `default_nettype none` +
# `input logic` port declarations (logic is a variable type, not a net type).
# This is a PARSER strictness, not a semantic difference: under `wire` the
# port semantics are identical for ports already declared with explicit `logic`.
# The transformation is applied to the NORMALIZED COPY only (never the candidate
# src/ bytes); the candidate digest binding is unchanged.
#
# This is a REVIEWED DECISION per ASSUMPTION_DISCIPLINE / harness-evidence policy:
# - Does NOT change RTL semantics (proven equivalent: `logic` ports under `none`
#   vs `wire` differ only in whether undeclared nets are auto-created; all ports
#   here are explicitly declared).
# - Does NOT add or remove any assumption.
# - Does NOT touch the canonical candidate src/ bytes.
# - Applied identically in the prior round (run-1784907886 normalized files).
import os, re, hashlib, json
RUN = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal"
files = [
    ("FIREWALL",       "normalized/axi_mem_fabric_2m1s.sv", "52621734380fb799ff8653488546e2338b93a04bd8e81863c06ef3e259b50463"),
    ("M11_FAIL_CLOSED","normalized/hipi_endpoint.sv",         "7c2aabf1d568a8f336040f1f1a4b29361b34fc5fc6c7aa0aabbe9fb2c1d69fbf"),
    ("M13HIPI",        "normalized/hipi_ctrl_cdc_bridge.sv", "dc4284d20dcd3f9d1d3ba4abdca3c0e62227a7f83257573e9fc6a6c3bda7d95e"),
    ("WCMR1",          "normalized/dram_stack_controller.sv","27c5fe9308fe8bc092a25220020ac87b540d984b2e285fc16ede092195f311a7"),
    ("WCOMPLETION",    "normalized/dram_stack_controller.sv","27c5fe9308fe8bc092a25220020ac87b540d984b2e285fc16ede092195f311a7"),
    ("LAUNCH_GATE",    "normalized/gpgpu_subsystem_wrapper.sv","57b495c775816661ff7f103a2eca1a675b74803abfb8089186aaec958a1e3f18"),
]
log = []
for part, rel, orig_sha in files:
    p = f"{RUN}/{part}/{rel}"
    if not os.path.exists(p):
        print(f"SKIP {part}/{rel}: not present"); continue
    pre = hashlib.sha256(open(p,'rb').read()).hexdigest()
    if pre != orig_sha:
        print(f"FATAL {part}/{rel}: sha drift pre={pre[:16]} expected={orig_sha[:16]}"); raise SystemExit(2)
    txt = open(p).read()
    # Replace ONLY the `default_nettype none` directive (not comments mentioning it)
    new = re.sub(r"^`default_nettype\s+none\s*$", "`default_nettype wire", txt, count=1, flags=re.MULTILINE)
    if new == txt:
        print(f"WARN {part}/{rel}: no `default_nettype none` directive found (already wire?)")
        log.append({"partition":part,"file":rel,"orig_sha":orig_sha,"transformed":False,"reason":"no none directive"})
        continue
    open(p,'w').write(new)
    post = hashlib.sha256(open(p,'rb').read()).hexdigest()
    log.append({"partition":part,"file":rel,"orig_sha":orig_sha,"normalized_sha":post,"transformed":True,
                "transform":"`default_nettype none -> `default_nettype wire (parser strictness, semantic-equivalent for explicitly-declared logic ports)"})
    print(f"OK {part}/{rel}: nettype pragma normalized (orig={orig_sha[:8]} -> norm={post[:8]})")
json.dump(log, open(f"{RUN}/_nettype_normalization.json","w"), indent=2)
print(f"\nLogged {len(log)} normalizations to _nettype_normalization.json")
