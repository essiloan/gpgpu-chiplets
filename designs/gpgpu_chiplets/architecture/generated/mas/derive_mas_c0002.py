#!/usr/bin/env python3
"""Derive MAS-C-0002 from MAS-C-0001 with 4 targeted fixes.

This is a MAS-stage derivation script, not an architecture spine mutation.
It reads the existing mas_candidate.json and writes an updated version
as the MAS-C-0002 successor.

Fixes:
  1. M14 first_fault_evt_payload_o port (168-bit, ARCH-RV-0001)
  2. M11 FSM structured contract (ARCH-RV-0002)
  3. Blocker consolidation 38/38 (ARCH-RV-0003)
  4. Information drift audit (scoreboard reclassification + counts)
"""
from __future__ import annotations

import json
import hashlib
import sys
from datetime import datetime, timezone
from pathlib import Path

MAS_DIR = Path(__file__).parent
MAS_FILE = MAS_DIR / "mas_candidate.json"

def load_mas() -> dict:
    with open(MAS_FILE, "r") as f:
        return json.load(f)

def save_mas(data: dict) -> None:
    with open(MAS_FILE, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")

def find_module(mas: dict, module_id: str) -> dict | None:
    for m in mas["modules"]:
        if m["module_id"] == module_id:
            return m
    return None

# --- Fix 1: M14 first_fault_evt_payload_o port ---
def fix1_m14_first_fault_port(mas: dict) -> None:
    m14 = find_module(mas, "M14")
    assert m14 is not None, "M14 not found"

    # Rename existing 128-bit snapshot to clarify purpose
    for port in m14["ports"]:
        if port["name"] == "first_fault_snapshot":
            port["name"] = "dram_error_snapshot_o"
            port["description"] = "128-bit CSR-readable local diagnostic register (ECC syndrome, bank, row, op). NOT the first-fault event payload."
            port["protocol"] = "register_bus (CSR-readable diagnostic)"
            break

    # Add the 168-bit first-fault event payload port
    ff_ports = [
        {
            "name": "first_fault_evt_payload_o",
            "direction": "output",
            "width": 168,
            "domain": "clk_mem",
            "protocol": "valid-only pulse",
            "description": "First-fault event payload to M01 aggregator (leg 3). Independent from dram_error_snapshot_o[127:0] which is a local diagnostic register."
        },
        {
            "name": "first_fault_evt_valid_o",
            "direction": "output",
            "width": 1,
            "domain": "clk_mem",
            "protocol": "first-fault req (hold-until-ack)"
        },
        {
            "name": "first_fault_evt_ack_i",
            "direction": "input",
            "width": 1,
            "domain": "clk_mem",
            "protocol": "first-fault ack from M01 aggregator"
        },
        {
            "name": "event_epoch_i",
            "direction": "input",
            "width": 16,
            "domain": "clk_mem",
            "protocol": "epoch broadcast from M02 (synchronized to clk_mem)"
        }
    ]
    m14["ports"].extend(ff_ports)
    m14["port_count"] = len(m14["ports"])

    # Add assertion
    m14["assertions"].append({
        "name": "assert_m14_ff_envelope_width",
        "type": "concurrent",
        "expression": "first_fault_evt_payload_o == 168 bits",
        "description": "First-fault event payload must be exactly 168 bits (SEQ32+CODE8+REQID8+ADDR64+SYNDROME32+RESET_CAUSE8+EVENT_EPOCH16)"
    })

    # Add connection CONN-069: M14 -> M01 first-fault (leg 3)
    mas["connections"].append({
        "connection_id": "CONN-069",
        "source_module": "M14",
        "source_port": "first_fault_evt_payload_o",
        "dest_module": "M01",
        "dest_port": "first_fault_leg3_m14",
        "protocol": "first-fault 168-bit envelope (hold-until-ack)",
        "width": 168,
        "domain_crossing": "CDC-08 (cbb_req_ack_sync, clk_mem->clk_sys, shared with M10 on leg 3)"
    })

# --- Fix 2: M11 FSM structured contract ---
def fix2_m11_fsm(mas: dict) -> None:
    m11 = find_module(mas, "M11")
    assert m11 is not None, "M11 not found"

    m11["fsm"] = {
        "name": "hipi_endpoint_lifecycle_fsm",
        "states": [
            "RESET", "LINK_INIT", "PHY_TRAIN", "LINK_UP",
            "ACTIVE", "DRAIN", "RETRY", "RETRAIN", "FATAL"
        ],
        "reset_state": "RESET",
        "transitions": [
            {"from": "RESET", "to": "LINK_INIT", "guard": "rst_n deasserted && phy_ready", "action": "start_init_sequence", "priority": 1},
            {"from": "LINK_INIT", "to": "PHY_TRAIN", "guard": "init_handshake_complete", "action": "start_phy_training", "priority": 1},
            {"from": "PHY_TRAIN", "to": "LINK_UP", "guard": "training_done && deskew_locked", "action": "advertise_link_up", "priority": 1},
            {"from": "PHY_TRAIN", "to": "FATAL", "guard": "training_timeout (>= train_timeout_cycles)", "action": "emit_first_fault(TRAIN_FAIL)", "priority": 2},
            {"from": "LINK_UP", "to": "ACTIVE", "guard": "partner_ready && credit_init_done", "action": "enable_traffic", "priority": 1},
            {"from": "LINK_UP", "to": "RETRAIN", "guard": "link_error_detected", "action": "quiesce_tx", "priority": 2},
            {"from": "ACTIVE", "to": "DRAIN", "guard": "drain_request || epoch_drain_trigger", "action": "stop_new_tx, drain_fifos", "priority": 1},
            {"from": "ACTIVE", "to": "RETRY", "guard": "crc_error_detected && arq_negotiation_count < 3", "action": "pause_tx, start_arq_replay", "priority": 2},
            {"from": "ACTIVE", "to": "FATAL", "guard": "unrecoverable_error || arq_negotiation_count >= 3", "action": "emit_first_fault(LINK_FATAL)", "priority": 3},
            {"from": "DRAIN", "to": "ACTIVE", "guard": "drain_complete && !quiesce_hold", "action": "resume_traffic", "priority": 1},
            {"from": "DRAIN", "to": "LINK_UP", "guard": "drain_complete && quiesce_hold", "action": "hold_quiesced", "priority": 2},
            {"from": "RETRY", "to": "ACTIVE", "guard": "replay_complete && partner_ack", "action": "resume_normal", "priority": 1},
            {"from": "RETRY", "to": "FATAL", "guard": "retry_timeout (>= arq_timeout_cycles)", "action": "emit_first_fault(ARQ_FAIL)", "priority": 2},
            {"from": "RETRAIN", "to": "PHY_TRAIN", "guard": "link_down_confirmed", "action": "restart_phy", "priority": 1},
            {"from": "RETRAIN", "to": "FATAL", "guard": "retrain_count >= max_retrain", "action": "emit_first_fault(RETRAIN_EXHAUST)", "priority": 2},
            {"from": "FATAL", "to": "RESET", "guard": "hard_reset_asserted", "action": "full_state_clear", "priority": 1}
        ],
        "illegal_state_behavior": "If FSM reaches an unencoded state, assert FATAL immediately and emit first_fault(FSM_ILLEGAL). One-hot encoding with parity check.",
        "timeout_integration": {
            "train_timeout_cycles": "blocked (OI-HIPI-003, freeze: >= 10000 cycles at clk_hipi)",
            "arq_timeout_cycles": "500ns / clk_hipi_period (frozen at idea: 250 cycles at 500 MHz)",
            "max_retrain": "3 (frozen at idea)"
        }
    }
    m11["fsm_state_count"] = 9

# --- Fix 3 & 4 helper: scoreboard reclassification ---
def fix4_scoreboard_reclassification(mas: dict) -> None:
    """Reclassify source_id_scoreboard as internal CBB within M08, not top-level."""
    # Find and remove scoreboard from top-level modules
    scoreboard = None
    for i, m in enumerate(mas["modules"]):
        if m["module_id"] == "M08-sub-01":
            scoreboard = m
            mas["modules"].pop(i)
            break

    if scoreboard is None:
        return  # Already removed

    # Add it as internal_cbb reference inside M08
    m08 = find_module(mas, "M08")
    assert m08 is not None
    if "internal_cbbs" not in m08:
        m08["internal_cbbs"] = []
    m08["internal_cbbs"].append({
        "cbb_id": "M08-sub-01",
        "module_name": scoreboard["module_name"],
        "level": "internal_cbb",
        "description": scoreboard["description"],
        "ports": scoreboard["ports"],
        "counters": scoreboard["counters"],
        "verification_obligations": scoreboard["verification_obligations"],
        "requirement_refs": scoreboard["requirement_refs"],
        "port_count": scoreboard["port_count"],
        "assertions": scoreboard.get("assertions", [])
    })


# --- Update MAS header for C-0002 ---
def update_header(mas: dict) -> None:
    mas["mas_candidate_id"] = "MAS-C-0002"
    mas["timestamp"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    mas["predecessor_id"] = "MAS-C-0001"
    mas["derivation_fixes"] = [
        "ARCH-RV-0001: M14 first_fault_evt_payload_o 168-bit port added (independent from 128-bit diagnostic snapshot)",
        "ARCH-RV-0002: M11 hipi_endpoint_lifecycle_fsm 9-state structured contract",
        "ARCH-RV-0003: Blocker consolidation 38/38 machine-readable (separate artifact)",
        "ARCH-RV-0004: Information drift audit (scoreboard reclassified as internal_cbb, count traceability)"
    ]


def main() -> None:
    mas = load_mas()

    # Apply fixes
    fix1_m14_first_fault_port(mas)
    fix2_m11_fsm(mas)
    fix4_scoreboard_reclassification(mas)
    update_header(mas)

    # Update inline blocker_determinism_audit reference to MAS-C-0002
    if "blocker_determinism_audit" in mas:
        mas["blocker_determinism_audit"]["mas_candidate_id"] = "MAS-C-0002"

    # Update requirement_traceability reference
    if "requirement_traceability" in mas:
        mas["requirement_traceability"]["mas_candidate_id"] = "MAS-C-0002"

    # Save
    save_mas(mas)

    # Compute digest
    with open(MAS_FILE, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()

    print(f"MAS-C-0002 written to {MAS_FILE}")
    print(f"sha256: {digest}")
    print(f"Modules: {len(mas['modules'])} canonical (scoreboard moved to internal_cbb)")
    print(f"Connections: {len(mas['connections'])}")
    print(f"M14 port_count: {find_module(mas, 'M14')['port_count']}")
    print(f"M11 fsm_state_count: {find_module(mas, 'M11')['fsm_state_count']}")


if __name__ == "__main__":
    main()
