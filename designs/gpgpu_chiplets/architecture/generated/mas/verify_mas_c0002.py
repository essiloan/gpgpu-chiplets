#!/usr/bin/env python3
"""Verify MAS-C-0002 integrity."""
import json, sys
from pathlib import Path

mas_path = Path("designs/gpgpu_chiplets/architecture/generated/mas/mas_candidate.json")
with open(mas_path) as f:
    m = json.load(f)

errors = []

# Check header
if m["mas_candidate_id"] != "MAS-C-0002":
    errors.append(f"candidate_id={m['mas_candidate_id']}, expected MAS-C-0002")
if m.get("predecessor_id") != "MAS-C-0001":
    errors.append(f"predecessor_id={m.get('predecessor_id')}, expected MAS-C-0001")

# Check module count
if len(m["modules"]) != 18:
    errors.append(f"modules={len(m['modules'])}, expected 18")

# Check M14 first-fault port
m14 = next((x for x in m["modules"] if x["module_id"] == "M14"), None)
if m14 is None:
    errors.append("M14 not found")
else:
    ff_port = next((p for p in m14["ports"] if p["name"] == "first_fault_evt_payload_o"), None)
    if ff_port is None:
        errors.append("M14 missing first_fault_evt_payload_o")
    elif ff_port["width"] != 168:
        errors.append(f"M14 first_fault_evt_payload_o width={ff_port['width']}, expected 168")
    # Check renamed snapshot
    snap = next((p for p in m14["ports"] if p["name"] == "dram_error_snapshot_o"), None)
    if snap is None:
        errors.append("M14 missing dram_error_snapshot_o (renamed from first_fault_snapshot)")
    elif snap["width"] != 128:
        errors.append(f"dram_error_snapshot_o width={snap['width']}, expected 128")
    # Check assertion
    ast = next((a for a in m14["assertions"] if a["name"] == "assert_m14_ff_envelope_width"), None)
    if ast is None:
        errors.append("M14 missing assert_m14_ff_envelope_width")

# Check M11 FSM
m11 = next((x for x in m["modules"] if x["module_id"] == "M11"), None)
if m11 is None:
    errors.append("M11 not found")
else:
    if m11["fsm"] is None:
        errors.append("M11 FSM still null")
    elif m11["fsm"]["name"] != "hipi_endpoint_lifecycle_fsm":
        errors.append(f"M11 FSM name wrong: {m11['fsm']['name']}")
    elif len(m11["fsm"]["states"]) != 9:
        errors.append(f"M11 FSM states={len(m11['fsm']['states'])}, expected 9")
    if m11["fsm_state_count"] != 9:
        errors.append(f"M11 fsm_state_count={m11['fsm_state_count']}, expected 9")

# Check scoreboard reclassification
m08 = next((x for x in m["modules"] if x["module_id"] == "M08"), None)
if m08 is None:
    errors.append("M08 not found")
else:
    cbbs = m08.get("internal_cbbs", [])
    if not any(c["cbb_id"] == "M08-sub-01" for c in cbbs):
        errors.append("M08 missing internal_cbb M08-sub-01")

# Check no M08-sub-01 at top level
if any(x["module_id"] == "M08-sub-01" for x in m["modules"]):
    errors.append("M08-sub-01 still at top level (should be internal_cbb)")

# Check connection CONN-069
conn069 = next((c for c in m["connections"] if c["connection_id"] == "CONN-069"), None)
if conn069 is None:
    errors.append("CONN-069 (M14->M01 first-fault) missing")
elif conn069["source_module"] != "M14" or conn069["dest_module"] != "M01":
    errors.append(f"CONN-069 wrong: {conn069['source_module']}->{conn069['dest_module']}")

# Check first_fault_network still lists M14 in leg 3
ffn = m.get("first_fault_network", {})
leg3 = next((l for l in ffn.get("legs", []) if l["leg_id"] == 3), None)
if leg3 is None:
    errors.append("first_fault_network leg 3 not found")
elif "M14" not in leg3.get("producers", []):
    errors.append("M14 not in first_fault_network leg 3 producers")

# Check connections total
if len(m["connections"]) != 69:
    errors.append(f"connections={len(m['connections'])}, expected 69")

if errors:
    print("FAIL: MAS-C-0002 verification errors:")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)
else:
    print("PASS: MAS-C-0002 integrity verified")
    print(f"  candidate_id: {m['mas_candidate_id']}")
    print(f"  modules: {len(m['modules'])} canonical")
    print(f"  M14 ports: {m14['port_count']} (includes 168-bit first_fault_evt_payload_o)")
    print(f"  M11 FSM: {m11['fsm']['name']} ({m11['fsm_state_count']} states)")
    print(f"  connections: {len(m['connections'])}")
    print(f"  M08 internal_cbbs: {[c['cbb_id'] for c in m08.get('internal_cbbs',[])]}")
    sys.exit(0)
