#!/usr/bin/env python3
"""Read-only: verify first-fault port naming across producers + M01's actual input surface +
the status-signal sources M03 consumes. Grades whether GHOST findings are name-variance vs true
missing ports."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
idx = json.loads((HERE / "port_index.json").read_text())


def ports(mid):
    return idx.get(mid, {}).get("ports", [])


print("=== first-fault-like OUTPUT ports per producer (graph expects first_fault_evt_payload_o) ===")
for mid in ("M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14"):
    ff = [(p["name"], p["dir"], p["w"]) for p in ports(mid)
          if "fault" in (p["name"] or "").lower() or "ff_" in (p["name"] or "").lower()]
    print(f"  {mid}: {ff if ff else 'NONE'}")

print("\n=== M01 full input surface (does it declare ff_leg / first_fault / rst_sys_n / scan_enable / irq?) ===")
for p in ports("M01"):
    print(f"  {p['dir']:6} {p['name']:22} w={p['w']} {p['dom']}")

print("\n=== status sources M03 consumes: do producers declare them? ===")
STATUS = [("M14", "dram_init_valid"), ("M14", "dram_ras_fault"), ("M11", "hipi_link_state"),
          ("M11", "hipi_profile_match"), ("M11", "hipi_u0_ready"), ("M08", "gpgpu_wrapper_ready"),
          ("M08", "gpgpu_wg_done"), ("M08", "gpgpu_fault"), ("M02", "clk_qualified"),
          ("M05", "irq_pending")]
for mid, name in STATUS:
    exact = any(p["name"] == name for p in ports(mid))
    near = [p["name"] for p in ports(mid) if any(t in (p["name"] or "").lower()
            for t in name.lower().split("_")) and p["dir"] == "output"]
    print(f"  {mid}.{name}: exact={exact}  near-outputs={near[:6]}")
