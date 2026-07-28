#!/usr/bin/env python3
"""Verify the regenerated MAS: schema-valid, idempotent, consistent with the ARCH-C-0007 contract
set, and that only the intended fields changed vs canonical."""
import json
import hashlib
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
STAGE = D / "architecture/generated/successor_ARCH-C-0008"
C7 = D / "architecture/generated/successor_normative_ARCH-C-0007/contract"
REGEN = STAGE / "contract/mas/mas.json"
CANON = D / "mas/mas.json"

fails = []


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


# 1. schema validity
import jsonschema  # noqa: E402
schema = json.loads((ROOT / ".claude/schemas/mas.schema.json").read_text())
mas = json.loads(REGEN.read_text())
try:
    jsonschema.validate(mas, schema)
    print("1. schema-valid: PASS")
except jsonschema.ValidationError as e:
    fails.append(f"schema: {e.message}")
    print("1. schema-valid: FAIL", e.message)

# 2. idempotence — re-run regen_mas.py and confirm byte-identical
before = sha(REGEN)
subprocess.run([sys.executable, str(STAGE / "regen_mas.py")], check=True, capture_output=True)
after = sha(REGEN)
print(f"2. idempotent: {'PASS' if before == after else 'FAIL'} ({before[:12]} == {after[:12]})")
if before != after:
    fails.append("regen not idempotent")

# 3. consistency vs ARCH-C-0007 contract set
c7_m01 = json.loads((C7 / "modules/mgmt/m01_gpgpu_chiplet_top.json").read_text())
c7_m03 = json.loads((C7 / "modules/mgmt/m03_local_system_controller.json").read_text())
c7_m02 = json.loads((C7 / "modules/mgmt/m02_clock_reset_manager.json").read_text())


def mod(mid):
    return next(m for m in mas["modules"] if m["module_id"] == mid)


m01_mas_ports = [p["name"] for p in mod("M01")["ports"]]
m01_c7_ports = [p["name"] for p in c7_m01["ports"]]
ok_m01 = "lifecycle_strap" in m01_mas_ports and len(m01_c7_ports) == 17 and len(m01_mas_ports) == 17
print(f"3a. M01 lifecycle_strap present + 17 ports both sides: {'PASS' if ok_m01 else 'FAIL'} "
      f"(mas={len(m01_mas_ports)}, c7={len(m01_c7_ports)})")
if not ok_m01:
    fails.append("M01 port mismatch")

m03_mas_ports = [p["name"] for p in mod("M03")["ports"]]
acks = {"dram_init_ack", "hipi_retrain_ack", "gpgpu_scoped_reset_ack"}
ok_m03 = acks <= set(m03_mas_ports)
print(f"3b. M03 3 acks present: {'PASS' if ok_m03 else 'FAIL'} (missing {acks - set(m03_mas_ports)})")
if not ok_m03:
    fails.append("M03 acks missing")

# M02 epoch cold-POR-only in both
mas_cold = any("cold POR" in str(c.get("description", "")) for c in mod("M02")["counters"])
c7_cold = any("cold POR" in str(c.get("description", "")) for c in c7_m02.get("counters", []))
ok_m02 = mas_cold and c7_cold
print(f"3c. M02 epoch cold-POR-only both sides: {'PASS' if ok_m02 else 'FAIL'} (mas={mas_cold}, c7={c7_cold})")
if not ok_m02:
    fails.append("M02 epoch wording mismatch")

# 4. scope of change vs canonical — only expected top keys + module/conn deltas
canon = json.loads(CANON.read_text())


def mod_of(obj, mid):
    return next(m for m in obj["modules"] if m["module_id"] == mid)


# unchanged modules must be byte-identical
changed_ids = {"M01", "M02", "M03"}
drift = []
for m in canon["modules"]:
    mid = m["module_id"]
    if mid in changed_ids:
        continue
    if json.dumps(m, sort_keys=True) != json.dumps(mod_of(mas, mid), sort_keys=True):
        drift.append(mid)
print(f"4a. only M01/M02/M03 modules changed: {'PASS' if not drift else 'FAIL'} (drifted: {drift})")
if drift:
    fails.append(f"unexpected module drift {drift}")

# connections: canonical + exactly 2 new edges, all canonical edges preserved
canon_edges = {(c["source_module"], c["source_port"], c["dest_module"], c["dest_port"]) for c in canon["connections"]}
mas_edges = {(c["source_module"], c["source_port"], c["dest_module"], c["dest_port"]) for c in mas["connections"]}
new_edges = mas_edges - canon_edges
lost_edges = canon_edges - mas_edges
exp_new = {("M01", "lifecycle_strap", "M04", "lifecycle_strap"),
           ("M04", "sysdbg_access_grant", "M06", "sysdbg_access_grant")}
ok_conn = new_edges == exp_new and not lost_edges
print(f"4b. exactly 2 expected new edges, 0 lost: {'PASS' if ok_conn else 'FAIL'} "
      f"(new={new_edges}, lost={lost_edges})")
if not ok_conn:
    fails.append("connection delta mismatch")

# 5. no first_fault_network / address_map / clock_plan drift
for k in ("first_fault_network", "address_map", "clock_plan", "cdc_crossings"):
    if json.dumps(canon.get(k), sort_keys=True) != json.dumps(mas.get(k), sort_keys=True):
        fails.append(f"{k} drifted")
        print(f"5. {k}: DRIFT")
print(f"5. first_fault/address/clock/cdc unchanged: {'PASS' if not any('drifted' in f for f in fails) else 'FAIL'}")

print("\nregen mas sha256:", sha(REGEN))
print("VERDICT:", "ALL PASS" if not fails else f"FAILS: {fails}")
sys.exit(1 if fails else 0)
