#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Emits the WP-CTRL verification_test_package manifest + verif_test_package_report.
# Schema-valid against verification_test_package.schema.json and
# verif_test_package_report.schema.json (which allOfs verif_stage_envelope).
import hashlib
import json
import sys
from pathlib import Path

PKG = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-CTRL")
SCHEMAS = Path("/home/s8/Babel/.claude/schemas")


def sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    src_files = [
        ("src/wp_ctrl_pkg.svh", "tb_header"),
        ("src/wp_ctrl_markers.svh", "tb_header"),
        ("src/wp_ctrl_axil_driver.svh", "tb_header"),
        ("src/wp_ctrl_sva.sv", "sva"),
        ("src/wp_ctrl_dut_shell.sv", "dut_shell"),
        ("src/wp_ctrl_tb_top.sv", "tb_top"),
        ("src/wp_ctrl_srcid_tb.sv", "tb_micro"),
        ("work/wp_ctrl_selftest.py", "selftest_driver"),
    ]
    sources = [{"path": str((PKG / rel).resolve()), "sha256": sha(PKG / rel),
                "role": role} for rel, role in src_files]

    tests = [
        ("WP-CTRL-AXIL-01", "directed", "SYS-008,SYS-047", "AXI-Lite CSR write+readback round-trip (page 2 system-ctrl)"),
        ("WP-CTRL-AXIL-02", "directed", "SYS-008,SYS-047", "AXI-Lite WSTRB byte-enable correctness"),
        ("WP-CTRL-AXIL-03", "directed", "SYS-008,SYS-013", "AXI-Lite DECERR on unmapped address 0x5000_0000 (not silently absorbed)"),
        ("WP-CTRL-AXIL-04", "directed", "SYS-008", "AXI-Lite page-0 identity read (RO)"),
        ("WP-CTRL-AXIL-05", "directed", "SYS-008,SYS-047", "AXI-Lite slave-1 (page 1) routing to M08 CSR stub"),
        ("WP-CTRL-FW-01", "directed", "SYS-013,SYS-019,SYS-037,SYS-039", "REV-001 firewall: 6 apertures ACCEPTED post-boot + denied hole DECERR (default_deny polarity)"),
        ("WP-CTRL-FW-02", "directed", "SYS-013,SYS-019,SYS-039", "aperture-enable-ignored + LOCKED-aperture-open mutation checkers"),
        ("WP-CTRL-FW-03", "directed", "SYS-013,SYS-019,SYS-039", "default_deny-stuck-open + POR-window-grant + launch_gate-bypass mutation checkers"),
        ("WP-CTRL-DEC-01", "directed", "SYS-008,SYS-013", "decode-miss->DECERR + policy-deny->SLVERR (not silently absorbed)"),
        ("WP-CTRL-JTAG-01", "directed", "SYS-057", "JTAG TAP IDCODE read after TLR"),
        ("WP-CTRL-JTAG-02", "directed", "SYS-057", "JTAG TAP SYSDBG denied in LOCKED lifecycle (scan isolation boundary)"),
        ("WP-CTRL-DFT-01", "directed", "SYS-014,SYS-043,SYS-057", "DFT test_mode entry: functional_clamp + test_mode_active"),
        ("WP-CTRL-DFT-02", "directed", "SYS-014,SYS-043,SYS-057", "DFT test_mode exit restores mission mode"),
        ("WP-CTRL-LC-01", "directed", "SYS-013,SYS-037,SYS-039", "LOCKED strap denies writes (firewall_default_deny sticky)"),
        ("WP-CTRL-LC-02", "directed", "SYS-013,SYS-037", "TEST strap default-open for debug_auth"),
        ("WP-CTRL-FF-01", "directed", "SYS-019,SYS-039", "M07 watchdog first-fault (0x67) priority + sticky"),
        ("WP-CTRL-FF-02", "directed", "SYS-019,SYS-039", "exactly-once winner ACK + ack-to-non-winner + double-ack mutation checkers"),
        ("WP-CTRL-FF-02B", "directed", "SYS-019,SYS-039", "stale-epoch-accept mutation checker"),
        ("WP-CTRL-FF-03", "directed", "SYS-019,SYS-039", "M04 SEC-leg fault wins over M07 CTRL-leg (priority)"),
        ("WP-CTRL-FF-04", "directed", "SYS-019,SYS-039", "stale-epoch drop (M16 epoch-stale path)"),
        ("WP-CTRL-FF-05", "directed", "SYS-019,SYS-039", "168-bit envelope field conservation per producer"),
        ("WP-CTRL-SRCID-01", "directed", "SYS-005,SYS-047", "AXI4 source-ID remap (RTL-C-0009 fix-D): AWID/ARID round-trip BID/RID conservation across real M09 CDC"),
    ]

    # Coverage model: enumerated coverpoints + bins (never just a target %).
    # Frozen-core internals (rtl/gpgpu/**) are OUTSIDE the denominator; these
    # coverpoints observe the ctrl-subsystem BOUNDARY only.
    bins = [
        {"coverpoint": "cp_axil_resp", "bins": [
            {"name": "okay", "condition": "s_axil_bresp==2'b00 || s_axil_rresp==2'b00"},
            {"name": "slverr", "condition": "policy-deny path observed"},
            {"name": "decerr", "condition": "unmapped address 0x5000_0000 observed"},
        ], "owner": "WP-CTRL"},
        {"coverpoint": "cp_firewall_aperture", "bins": [
            {"name": f"aperture{i}_open", "condition": f"firewall_aperture_enable[{i}]==1 && lifecycle_valid"} for i in range(6)
        ] + [{"name": "all_closed_locked", "condition": "lifecycle==LOCKED && aperture_enable==0"}], "owner": "WP-CTRL"},
        {"coverpoint": "cp_lifecycle_state", "bins": [
            {"name": "test", "condition": "lifecycle==2'b00"},
            {"name": "dev", "condition": "lifecycle==2'b01"},
            {"name": "locked", "condition": "lifecycle==2'b10"},
        ], "owner": "WP-CTRL"},
        {"coverpoint": "cp_jtag_tap_state", "bins": [
            {"name": "idcode_captured", "condition": "TAP IDCODE read after TLR"},
            {"name": "sysdbg_denied_locked", "condition": "SYSDBG access denied in LOCKED"},
        ], "owner": "WP-CTRL"},
        {"coverpoint": "cp_dft_mode", "bins": [
            {"name": "test_mode_active_entry", "condition": "functional_clamp && test_mode_active"},
            {"name": "test_mode_exit_restore", "condition": "mission mode restored after exit"},
        ], "owner": "WP-CTRL"},
        {"coverpoint": "cp_first_fault", "bins": [
            {"name": "ff_m07_watchdog_0x67", "condition": "fault_code==0x67 + sticky"},
            {"name": "ff_m04_sec_priority", "condition": "M04 SEC-leg wins over M07"},
            {"name": "ff_envelope_168b_fields", "condition": "epoch/code/reqid/addr/syndrome/reset_cause conservation"},
        ], "owner": "WP-CTRL"},
        {"coverpoint": "cp_srcid_remap", "bins": [
            {"name": "bid_eq_awid", "condition": "BID==captured AWID"},
            {"name": "rid_eq_arid", "condition": "RID==captured ARID"},
        ], "owner": "WP-CTRL"},
    ]
    exclusions = [
        {"scope": "rtl/gpgpu/** (frozen GPU core, 285 files)",
         "reason": "FROZEN_CORE_READ_ONLY: frozen core internals are outside the WP-CTRL denominator; only the ctrl-subsystem boundary is observed.",
         "approval": "pending — bba-verif-coverage + external ledger own exclusion approval (NO_SELF_CLOSURE)"},
        {"scope": "rtl/dram/** (MEM1G_4H DRAM blackbox)",
         "reason": "Out of WP-CTRL scope; owned by WP-DRAM. Listed for denominator transparency only.",
         "approval": "n/a (different WP)"},
    ]

    manifest = {
        "schema_version": "1.0",
        "package_id": "WP-CTRL",
        "sources": sources,
        "tests": [{"test_id": t[0], "kind": t[1], "seed_policy": "fixed",
                   "requirement_ids": t[2].split(","), "description": t[3]} for t in tests],
        "checkers": [
            "wp_ctrl_sva (P-LC-001 LOCKED->default_deny, P-FF-001 code-nonzero, P-FF-002 single-ack, P-SRCID-001 BID/RID conservation)",
            "tb_top scoreboard (axil resp, firewall aperture, lifecycle, decode-miss->DECERR, policy-deny->SLVERR, first-fault priority/sticky, mutation checkers)",
            "srcid_tb scoreboard (AWID->BID, ARID->RID conservation across M09 CDC)",
        ],
        "coverage_model": {"bins": bins, "exclusions": exclusions},
        "watchdog_timeout_s": 200,  # 200us sim ceiling in tb_top; srcid_tb 10us
    }

    # Validate against schema
    try:
        import jsonschema
        schema = json.loads((SCHEMAS / "verification_test_package.schema.json").read_text())
        jsonschema.validate(manifest, schema)
    except ImportError:
        pass  # jsonschema optional at emit time; coordinator re-validates
    except Exception as e:
        print("MANIFEST SCHEMA FAIL:", e, file=sys.stderr)
        sys.exit(1)

    (PKG / "test_package_manifest.json").write_text(json.dumps(manifest, indent=2))
    print("wrote test_package_manifest.json (%d tests, %d coverpoints, %d exclusions)" %
          (len(manifest["tests"]), len(bins), len(exclusions)))


if __name__ == "__main__":
    main()
