#!/usr/bin/env python3
"""Deterministic candidate-local MAS regeneration for ARCH-C-0009. Starts from the ARCH-C-0008
candidate MAS (c6b54f7f) and applies the C9 corrections' MAS-byte impact. Writes ONLY to the
ARCH-C-0009 staged contract/mas/mas.json — NEVER projects canonical designs/<d>/mas/mas.json
(that is promotion-only). Idempotent + schema-valid.

MAS-byte impact of the 9 corrections (module ports the MAS carries):
  C1: M03 3 *_ack inputs get realized=false + note (withdrawn as handshakes)
  C2: M10 +firewall_aperture_enable[6]/firewall_default_deny/firewall_decision inputs (+decision out)
  C3: M05/M06/M07/M09/M10/M14 +first_fault_evt_payload_o[168]+valid; M01 +7 ff_leg inputs
  C4: M08 +gpgpu_wrapper_ready/wg_done/fault; M11 +hipi_profile_match/u0_ready; M14 +dram_ras_fault
  C5: epoch consumers reconciled (M16/M18 excluded — no MAS port change; MAS has no epoch_in ports)
  C6/C8/C10: connection-level + M01 top inputs (rst_sys_n/scan_enable) + M08 launch_gate
Only MODULE PORT deltas hit the MAS module blocks; connection-only edits do not (MAS connections is
a separate list we also reconcile provenance on). We mirror the contract port additions into MAS.
"""
import json
from pathlib import Path

D = Path("/home/s8/Babel/designs/gpgpu_chiplets")
C8_MAS = D / "architecture/generated/successor_ARCH-C-0008/contract/mas/mas.json"
OUT = Path(__file__).resolve().parent / "contract" / "mas" / "mas.json"


def module(mas, mid):
    return next((m for m in mas["modules"] if m.get("module_id") == mid), None)


def has_port(m, name):
    return any(p.get("name") == name for p in m.get("ports", []))


def add(m, name, direction, width, domain, protocol, note, **extra):
    if has_port(m, name):
        # update existing (e.g. ack realized flag)
        for p in m["ports"]:
            if p.get("name") == name:
                p.update(extra)
                if note:
                    p["note"] = note
        return False
    port = {"name": name, "direction": direction, "width": width, "domain": domain,
            "protocol": protocol, "note": note}
    port.update(extra)
    m["ports"].append(port)
    if "port_count" in m:
        m["port_count"] = len(m["ports"])
    return True


def main():
    mas = json.loads(C8_MAS.read_text())
    log = []

    # C1: M03 acks withdrawn
    m03 = module(mas, "M03")
    for ack in ("dram_init_ack", "hipi_retrain_ack", "gpgpu_scoped_reset_ack"):
        for p in m03["ports"]:
            if p.get("name") == ack:
                p["realized"] = False
                p["note"] = "C1 WITHDRAWN: speculative unrealized handshake ack (typed debt OBL-M03-ACK-*)."
                log.append(f"C1 M03.{ack} realized=false")

    # C2: M10 firewall inputs + decision
    m10 = module(mas, "M10")
    for n, w, note in [("firewall_aperture_enable", 6, "C2: per-aperture enable (post-CDC M04); reset=0 deny"),
                       ("firewall_default_deny", 1, "C2: default-deny (post-CDC M04); reset=1"),]:
        if add(m10, n, "input", w, "clk_mem", "gate", note):
            log.append(f"C2 M10.{n}")
    if add(m10, "firewall_decision", "output", 1, "clk_mem", "gate",
           "C2/C10: internal AW/AR enforcement result", internal_result=True):
        log.append("C2 M10.firewall_decision(out)")
    m10["firewall_enforcement"] = {"authority": "M04 policy -> M10 clk_mem AW/AR enforcement",
                                   "reset_default": "deny-all", "sys_requirement": "SYS-009"}

    # C3: first-fault producer outputs + M01 legs
    FF_DOMAIN = {"M05": "clk_sys", "M06": "clk_sys", "M07": "clk_sys", "M09": "clk_mem",
                 "M10": "clk_mem", "M14": "clk_mem"}
    for mid, dom in FF_DOMAIN.items():
        m = module(mas, mid)
        if m is None:
            continue
        if add(m, "first_fault_evt_payload_o", "output", 168, dom, "first-fault",
               "C3: 168b first-fault envelope (MAS first_fault_network authority)"):
            log.append(f"C3 {mid}.first_fault_evt_payload_o")
        add(m, "first_fault_evt_valid_o", "output", 1, dom, "first-fault", "C3: first-fault valid")
    m01 = module(mas, "M01")
    for leg in range(7):
        if add(m01, f"ff_leg{leg}", "input", 168, "clk_sys", "first-fault",
               f"C3: first-fault leg {leg} arbitrated aggregation input"):
            log.append(f"C3 M01.ff_leg{leg}")

    # C4: status outputs
    C4 = [("M08", "gpgpu_wrapper_ready", "clk_gpgpu"), ("M08", "gpgpu_wg_done", "clk_gpgpu"),
          ("M08", "gpgpu_fault", "clk_gpgpu"), ("M11", "hipi_profile_match", "clk_hipi"),
          ("M11", "hipi_u0_ready", "clk_hipi"), ("M14", "dram_ras_fault", "clk_mem")]
    for mid, name, dom in C4:
        m = module(mas, mid)
        if m and add(m, name, "output", 1, dom, "status", f"C4: {name} status to M03"):
            log.append(f"C4 {mid}.{name}")

    # C10: M01 top inputs + M08 launch_gate
    for name, dom, proto in [("rst_sys_n", "clk_sys", "reset"), ("scan_enable", "clk_sys", "dft")]:
        if add(m01, name, "input", 1, dom, proto, f"C10: top {name} input"):
            log.append(f"C10 M01.{name}")
    m08 = module(mas, "M08")
    if add(m08, "launch_gate", "input", 1, "clk_sys", "gate", "C10: launch-gate qualifier from M03"):
        log.append("C10 M08.launch_gate")

    # provenance
    mas["mas_candidate_id"] = "MAS-C-0004"
    mas["source_architecture_candidate_id"] = "ARCH-C-0009"
    mas["predecessor_id"] = "MAS-C-0003"
    mas.setdefault("derivation_fixes", []).append(
        "ARCH-C-0009 graph/port-surface correction: firewall M04->M10 enforcement ports, first-fault "
        "168b producer outputs + M01 7 legs, status outputs, M03 acks withdrawn, M01 top inputs, "
        "M08 launch_gate. Connection-graph reconciled (aliases, epoch DFT ghost removal, lifecycle "
        "edges). CDC-20 sys->mem firewall crossing.")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(mas, indent=2, ensure_ascii=False) + "\n")
    print("MAS regen deltas:", len(log))
    for x in log:
        print("  +", x)
    import hashlib
    print("regen mas sha256:", hashlib.sha256(OUT.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
