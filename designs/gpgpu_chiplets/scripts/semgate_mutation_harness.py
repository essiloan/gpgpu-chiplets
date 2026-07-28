#!/usr/bin/env python3
"""Negative-mutation harness for the gpgpu_chiplets semantic_contract_gate (C3H F-04).

A gate check that can only PASS is worse than no check — it gives false assurance.
This harness proves the gate has TEETH: for each mutation it copies the design
subtree (mas/ + arch_spec/ + scripts/) to a fresh mkdtemp, applies ONE targeted
corruption to the COPY, runs the gate against that copy via BB_SEMGATE_DESIGN_ROOT,
and asserts the gate exits NONZERO **and** the expected check_id is among the
failing checks. The unmutated copy must PASS (baseline). Any mutation the gate
misses is a hole and fails the suite (nonzero exit).

The post-C3G review (spec_review_g3_recursive_post_c3g_...) found the C3G gate was
coverage-bounded: it MISSED M2/M5/M6/X1/X2/X3/X5. This harness re-runs all 15
original mutations plus the C3H additions and requires the C3H gate to catch them.

No design/spec file is mutated in place — every mutation lands only in a throwaway
mkdtemp copy, removed with shutil.rmtree (NOT the `rm` shell command). Run:
    $BB_CAD_PYTHON designs/gpgpu_chiplets/scripts/semgate_mutation_harness.py
Exit 0 == every mutation caught by its expected check; nonzero == a hole.
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

DESIGN_ROOT = Path(__file__).resolve().parent.parent
GATE = DESIGN_ROOT / "scripts" / "semantic_contract_gate.py"
PYTHON = sys.executable  # invoked via BB_CAD_PYTHON, so sys.executable is the .venv


def _copy_design() -> Path:
    """Copy the gate-relevant subtree into a fresh mkdtemp and return the root."""
    tmp = Path(tempfile.mkdtemp(prefix="semgate_mut_"))
    for sub in ("mas", "arch_spec", "scripts"):
        src = DESIGN_ROOT / sub
        if src.exists():
            shutil.copytree(src, tmp / sub)
    return tmp


def _run_gate(root: Path) -> tuple[int, dict]:
    """Run the gate against a design-root copy. Returns (exit_code, report_dict)."""
    out_json = root / "mas" / "semantic_contract_gate_evidence.json"
    env = {"BB_SEMGATE_DESIGN_ROOT": str(root), "PATH": "/usr/bin:/bin"}
    # Preserve the venv so systemrdl/yaml import.
    import os

    full_env = dict(os.environ)
    full_env.update(env)
    proc = subprocess.run(
        [PYTHON, str(GATE), "--out", str(out_json), "--quiet"],
        capture_output=True,
        text=True,
        env=full_env,
    )
    report = {}
    try:
        report = json.loads(out_json.read_text())
    except Exception:  # noqa: BLE001
        pass
    return proc.returncode, report


def _failing_checks(report: dict) -> set[str]:
    return {
        c["check_id"]
        for c in report.get("checks", [])
        if c["status"] in ("fail", "error")
    }


# --------------------------------------------------------------------------
# Mutators — each takes the temp design root and applies ONE corruption.
# Return a short description string. Each is paired with the check_id that MUST
# be in the failing set afterwards.
# --------------------------------------------------------------------------
FF = lambda r: r / "mas" / "interfaces" / "first_fault_event.yaml"
EC = lambda r: r / "arch_spec" / "ID" / "error_code.yaml"
IFACE = lambda r: r / "mas" / "interfaces" / "axi4_lite_32.yaml"
RDL = lambda r: r / "arch_spec" / "REG" / "system_registers.rdl"
TREE = lambda r: r / "mas" / "module_tree.md"
M05_TASKS = lambda r: r / "mas" / "M05_system_csr" / "tasks.md"


def _sub(path: Path, old: str, new: str, count: int = 1) -> None:
    t = path.read_text()
    if old not in t:
        raise RuntimeError(f"mutator anchor not found in {path.name}: {old!r}")
    path.write_text(t.replace(old, new, count))


def _glob_mas(root: Path, module: str) -> Path:
    matches = sorted((root / "mas").glob(f"{module}_*"))
    return matches[0] / "MAS.md"


# --------------------------------------------------------------------------
# Each mutation: (id, expected_check_id, description, mutator(root) -> None)
# --------------------------------------------------------------------------
def m_M1(r):  # delete a producer leg from the impl authority → C10 (b) only_auth
    _sub(FF(r),
         "  - module: M18\n", "", 1)
    # M18 owns 0x69; deleting its leg leaves 0x69 in capture_producers with no impl owner.
MUT = []
MUT.append(("M1", "C10", "delete a producer leg (M18) — code owned by authority, no impl leg", m_M1))


def m_M2(r):  # delete a real module first-fault port, keep the YAML leg → C9
    mas = _glob_mas(r, "M08")
    _sub(mas, "first_fault_valid_o", "first_fault_valid_DELETED_o", 99)
MUT.append(("M2", "C9", "delete/rename a real M08 first-fault port, keep YAML leg", m_M2))


def m_M3(r):  # corrupt AXI request addr width (keep 120 sum) → C8
    _sub(IFACE(r), "addr: 64", "addr: 63")
    _sub(IFACE(r), "prot: 3", "prot: 4")
MUT.append(("M3", "C8", "AXI request addr/prot width swap (sum kept)", m_M3))


def m_M4a(r):  # remove event_epoch_bits from envelope → C11
    _sub(FF(r), 'event_epoch_bits: "167:152"', 'event_epoch_bits_REMOVED: "167:152"')
MUT.append(("M4a", "C11", "remove transport_envelope.event_epoch_bits", m_M4a))


def m_M4b(r):  # corrupt envelope width 168→152 → C11 (and C12)
    # anchor on the transport_envelope block's width_bits (indented), NOT the
    # top-level envelope_width_bits scalar.
    _sub(FF(r), "    width_bits: 168", "    width_bits: 152")
MUT.append(("M4b", "C11", "envelope width_bits 168→152", m_M4b))


def m_M5(r):  # change the fan-in CBB DataWidth 168→152 in module_tree → C13
    # A real carrier-width regression flips DataWidth everywhere it is declared;
    # C13 keys on DataWidth=168 within ±1 line of each named instance.
    _sub(TREE(r), "DataWidth=168", "DataWidth=152", 99)
MUT.append(("M5", "C13", "fan-in CBB DataWidth 168→152 in module_tree", m_M5))


def m_M6(r):  # delete the aggregator helper from module_tree → C13
    _sub(TREE(r), "m01_first_fault_aggregator", "m01_first_fault_DELETED", 99)
MUT.append(("M6", "C13", "delete m01_first_fault_aggregator helper from module_tree", m_M6))


def m_M7(r):  # leg membership side mismatch vs capture_legs → C10 (d)
    _sub(FF(r), "LEG_DFT:   { clock_domain: scan_clk_functional, cdc_primitive: u_ff_cdc_dft,                 members: [M17, M18] }",
                "LEG_DFT:   { clock_domain: scan_clk_functional, cdc_primitive: u_ff_cdc_dft,                 members: [M17] }")
MUT.append(("M7", "C10", "aggregator_legs LEG_DFT membership != capture_legs", m_M7))


def m_M8(r):  # restore a retired 1-bit port as an active row in M05 tasks → C11
    t = M05_TASKS(r)
    txt = t.read_text()
    inject = "\n| m08_first_fault_valid_i | in | 1 | clk_sys | rst_sys_n | M08 | RESTORED retired 1-bit |\n"
    t.write_text(txt + inject)
MUT.append(("M8", "C11", "restore retired 1-bit m08_first_fault_valid_i as active M05 row", m_M8))


def m_M9(r):  # add a spurious FIRST_FAULT we-register (count 8→9) → C9
    _sub(RDL(r),
         "    FIRST_FAULT_CLEAR_t    FIRST_FAULT_CLEAR    @0x03C;",
         "    FIRST_FAULT_SYNDROME_t FIRST_FAULT_SPURIOUS @0x048;\n    FIRST_FAULT_CLEAR_t    FIRST_FAULT_CLEAR    @0x03C;")
MUT.append(("M9", "C9", "add a spurious 9th FIRST_FAULT we-register in RDL", m_M9))


def m_X1(r):  # delete a redundantly-owned producer leg member (M12 from LEG_HIPI) → C10/C17
    # C3I topology: LEG_HIPI = [M11, M12]. Dropping M12 from aggregator_legs (but it
    # stays in capture_legs) is a membership mismatch.
    _sub(FF(r), "cdc_primitive: u_ff_cdc_hipi,                members: [M11, M12] }",
                "cdc_primitive: u_ff_cdc_hipi,                members: [M11] }")
MUT.append(("X1", "C10", "delete member M12 from aggregator_legs LEG_HIPI (mismatch vs capture_legs)", m_X1))


def m_X2(r):  # corrupt a producer port NAME to garbage (keep the YAML dict key) → C9
    _sub(FF(r), "valid: m10_first_fault_valid_o", "valid: m10_first_fault_GARBAGE_o")
MUT.append(("X2", "C9", "corrupt a producer port name in YAML (M10 valid) to garbage", m_X2))


def m_X3(r):  # payload field-swap: syndrome 32→24 + reset_cause 8→16 (sum kept) → C12
    _sub(FF(r), "syndrome[39:8]", "syndrome[31:8]")
    _sub(FF(r), "reset_cause[7:0]", "reset_cause[15:0]")
MUT.append(("X3", "C12", "envelope field-swap syndrome 32→24 + reset_cause 8→16 (168 sum kept)", m_X3))


def m_X4(r):  # false code claim: a leg claims a code it doesn't own in authority → C10
    _sub(FF(r), 'owns_fault_codes: ["0x68"]', 'owns_fault_codes: ["0x68", "0x11"]')
MUT.append(("X4", "C10", "M17 leg falsely claims 0x11 (owned by M11 in authority)", m_X4))


def m_X5(r):  # delete a real RDL we-register (FIRST_FAULT_SYNDROME; count 8→7) → C9
    _sub(RDL(r), "    FIRST_FAULT_SYNDROME_t FIRST_FAULT_SYNDROME @0x038;\n", "")
MUT.append(("X5", "C9", "delete a real RDL we-register (FIRST_FAULT_SYNDROME; 8→7)", m_X5))


# --------------------------------------------------------------------------
# Transaction-model mutations (C3H): prove the escape/ordering rules have teeth.
# These corrupt the STRUCTURAL contract that encodes each behavior.
# --------------------------------------------------------------------------
def m_T1(r):  # collapse M09 dual-domain split back to one bundle → C14 (cross-domain scalar reuse)
    # remove the mem-side bundle so M09 (a dual_domain_split leg) presents <2 bundles
    f = FF(r)
    txt = f.read_text()
    # delete the ports_mem block of M09 (up to the next 'ports' or '- module')
    txt = re.sub(r"\n    ports_mem:.*?(?=\n    ports_|\n  - module: M12)", "", txt, count=1, flags=re.S)
    f.write_text(txt)
MUT.append(("T1", "C14", "collapse M09 dual-domain split (drop mem bundle) — cross-domain scalar reuse", m_T1))


def m_T2(r):  # route M11 first-fault through the M13 120/51 ctrl mailbox (F-07 violation) → C14
    _sub(FF(r), "  u_ff_cdc_hipi:  { cbb: cbb_req_ack_sync, data_width: 168",
                "  u_ff_cdc_hipi:  { cbb: cbb_req_ack_sync, data_width: 120", 1)
MUT.append(("T2", "C14", "u_ff_cdc_hipi width 168→120 (M11 escape folded onto M13 ctrl mailbox width)", m_T2))


def m_T3(r):  # drop the stale-epoch bounded-ack rule → C11
    _sub(FF(r), "on_mismatch: bounded_ack_and_drop", "on_mismatch: silent_overwrite")
MUT.append(("T3", "C11", "stale_epoch_drop.on_mismatch bounded_ack_and_drop → silent_overwrite", m_T3))


def m_T4(r):  # remove an epoch source port from a split bundle → C14 (undefined epoch)
    _sub(FF(r), "      event_epoch: m09_first_fault_event_epoch_gpgpu_o\n", "", 1)
MUT.append(("T4", "C14", "remove event_epoch from M09 gpgpu bundle (undefined epoch source)", m_T4))


def m_T5(r):  # break envelope field ordering (swap event_epoch to low bits) → C12
    _sub(FF(r),
         "{ event_epoch[167:152], launch_sequence[151:120]",
         "{ event_epoch[15:0], launch_sequence[151:120]")
MUT.append(("T5", "C12", "move event_epoch to [15:0] (envelope field boundary corruption)", m_T5))


# --------------------------------------------------------------------------
# C3I mutations (N-series): prove the four NEW checks C15..C18 have teeth, plus
# the F-01/F-02/F-05/F-10 topology relocations. Each corrupts the structural
# contract encoding one C3I fix and must be caught by the expected check.
# --------------------------------------------------------------------------
def m_N1(r):  # delete M11's system-epoch input → C15 (producer epoch source gone)
    mas = _glob_mas(r, "M11")
    _sub(mas, "current_epoch_hipi_i", "current_epoch_hipi_DELETED", 99)
MUT.append(("N1", "C15", "delete M11 current_epoch_hipi_i (F-01 system-epoch source)", m_N1))


def m_N2(r):  # make M11 event_epoch row cite link_epoch as basis → C15
    mas = _glob_mas(r, "M11")
    t = mas.read_text()
    out = []
    for line in t.splitlines():
        if line.lstrip().startswith("|") and "m11_first_fault_event_epoch_o" in line:
            # inject a positive link_epoch basis claim (strip the negating words)
            line = "| m11_first_fault_event_epoch_o[15:0] | out | 16 | clk_hipi | rst_hipi_n | to M05 | stamps link_epoch as the event epoch basis |"
        out.append(line)
    mas.write_text("\n".join(out))
MUT.append(("N2", "C15", "M11 event_epoch row claims link_epoch basis (F-01 regression)", m_N2))


def m_N3(r):  # remove a §7 fan-out consumer's real epoch input → C16 (dangling promise)
    # M02 §7 lists M08 as an epoch consumer; delete M08's epoch input port so the
    # §7 promise dangles.
    mas = _glob_mas(r, "M08")
    _sub(mas, "current_epoch_i", "current_epoch_DELETED_i", 99)
MUT.append(("N3", "C16", "delete M08 current_epoch_i (M02 §7 names it but port gone)", m_N3))


def m_N4(r):  # break M02 sole-ownership: event_epoch owner flips off per_producer → C16
    _sub(FF(r), "event_epoch:      { owner: per_producer", "event_epoch:      { owner: M09")
MUT.append(("N4", "C16", "fill_ownership.event_epoch.owner per_producer→M09 (sole-owner break)", m_N4))


def m_N5(r):  # put M13 back in LEG_HIPI (aggregator_legs) → C10 (membership mismatch)
    # M13 stays LEG_CTRL in producer_legs, so C17 (which walks producer_legs) does not
    # see this; the extra aggregator_legs membership is caught by C10 (vs capture_legs)
    # + C14 (graph) + C18 (member_order incompleteness). C10 is the direct detector.
    _sub(FF(r), "cdc_primitive: u_ff_cdc_hipi,                members: [M11, M12] }",
                "cdc_primitive: u_ff_cdc_hipi,                members: [M11, M12, M13] }")
MUT.append(("N5", "C10", "restore M13 into aggregator_legs LEG_HIPI (F-02 regression; caught by C10/C14/C18)", m_N5))


def m_N6(r):  # flip M13 producer clock_domain clk_sys→clk_hipi → C17
    _sub(FF(r),
         "  - module: M13\n    role: hipi_ctrl_cdc_bridge\n    aggregator_leg: LEG_CTRL\n    clock_domain: clk_sys",
         "  - module: M13\n    role: hipi_ctrl_cdc_bridge\n    aggregator_leg: LEG_CTRL\n    clock_domain: clk_hipi")
MUT.append(("N6", "C17", "M13 producer clock_domain clk_sys→clk_hipi (F-02 domain lie)", m_N6))


def m_N7(r):  # M13 cdc_primitive none_same_domain→u_ff_cdc_hipi → C17
    _sub(FF(r),
         "  - module: M13\n    role: hipi_ctrl_cdc_bridge\n    aggregator_leg: LEG_CTRL\n    clock_domain: clk_sys\n    cdc_primitive: none_same_domain",
         "  - module: M13\n    role: hipi_ctrl_cdc_bridge\n    aggregator_leg: LEG_CTRL\n    clock_domain: clk_sys\n    cdc_primitive: u_ff_cdc_hipi")
MUT.append(("N7", "C17", "M13 cdc none_same_domain→u_ff_cdc_hipi (F-02/F-07 regression)", m_N7))


def m_N8(r):  # fill_ownership.launch_sequence.owner → nonexistent module → C18
    _sub(FF(r), "launch_sequence:  { owner: M08, source_port: m08_launch_sequence_snapshot_o",
                "launch_sequence:  { owner: M99, source_port: m08_launch_sequence_snapshot_o")
MUT.append(("N8", "C18", "fill_ownership.launch_sequence.owner M08→M99 (unresolvable)", m_N8))


def m_N9(r):  # fill_ownership source_port renamed to a port that doesn't exist → C18
    _sub(FF(r), "source_port: m08_launch_sequence_snapshot_o",
                "source_port: m08_launch_sequence_GHOST_o")
MUT.append(("N9", "C18", "launch_sequence source_port → nonexistent M08 port", m_N9))


def m_N10(r):  # delete the member_order block → C18
    f = FF(r)
    txt = f.read_text()
    txt = re.sub(r"\n    member_order:\n(?:      .*\n)+", "\n", txt, count=1)
    f.write_text(txt)
MUT.append(("N10", "C18", "delete aggregator.arbitration.member_order block (F-05)", m_N10))


def m_N11(r):  # duplicate a member in a member_order leg → C18
    _sub(FF(r), "LEG_CTRL:  [M06, M07, M16, M13]", "LEG_CTRL:  [M06, M07, M16, M16]")
MUT.append(("N11", "C18", "member_order LEG_CTRL duplicate M16 (non-unique rank)", m_N11))


def m_N12(r):  # member_order missing a real member → C18
    _sub(FF(r), "LEG_CTRL:  [M06, M07, M16, M13]", "LEG_CTRL:  [M06, M07, M16]")
MUT.append(("N12", "C18", "member_order LEG_CTRL drops M13 (incomplete vs membership)", m_N12))


# --------------------------------------------------------------------------
# C3K G3 (Worker C) mutations: prove the five NEW checks C19..C23 have teeth.
# Each corrupts the structural contract encoding one C3K fix / gate blind spot.
# --------------------------------------------------------------------------
MAN = lambda r: r / "arch_spec" / "SYS" / "counter_validation_manifest.yaml"
M01_MAS_F = lambda r: r / "mas" / "M01_gpgpu_chiplet_top" / "MAS.md"
M05_MAS_F = lambda r: r / "mas" / "M05_system_csr" / "MAS.md"
M02_MAS_F = lambda r: r / "mas" / "M02_clock_reset_manager" / "MAS.md"


# ---- C23: tree-wide counter representability / reachability (generalizes G1) ----
def m_K1(r):  # manifest M03 width 9→8 → representability 2^8<=256 → C23
    _sub(MAN(r),
         "counter_reg: recovery_drain_count_q\n    counter_direction: up\n    width_bits: 9",
         "counter_reg: recovery_drain_count_q\n    counter_direction: up\n    width_bits: 8")
MUT.append(("K1", "C23", "manifest M03 recovery_drain_count_q width 9→8 (2^8=256 not > 256, dead-counter)", m_K1))


def m_K2(r):  # manifest M03 comparator >=→== → up-counter '==' → C23
    _sub(MAN(r),
         'threshold_expr: "RecoveryDrainTimeoutCycles (9\'d256)"\n    comparator: ">="',
         'threshold_expr: "RecoveryDrainTimeoutCycles (9\'d256)"\n    comparator: "=="')
MUT.append(("K2", "C23", "manifest M03 comparator >=→== (dead-counter compare form)", m_K2))


def m_K3(r):  # manifest M03 saturating_no_wrap true→false → C23
    _sub(MAN(r),
         'threshold_expr: "RecoveryDrainTimeoutCycles (9\'d256)"\n    comparator: ">="\n    saturating_no_wrap: true',
         'threshold_expr: "RecoveryDrainTimeoutCycles (9\'d256)"\n    comparator: ">="\n    saturating_no_wrap: false')
MUT.append(("K3", "C23", "manifest M03 saturating_no_wrap true→false (wrap re-enabled)", m_K3))


def m_K4(r):  # live M03 [8:0]→[7:0] while manifest still 9-bit → live-vs-manifest drift → C23
    for fn in ("MAS.md", "FSM.md", "datapath.md", "tasks.md", "verification.md"):
        p = r / "mas" / "M03_local_system_controller" / fn
        if p.exists():
            t = p.read_text()
            if "recovery_drain_count_q[8:0]" in t:
                p.write_text(t.replace("recovery_drain_count_q[8:0]", "recovery_drain_count_q[7:0]"))
MUT.append(("K4", "C23", "live M03 recovery_drain_count_q[8:0]→[7:0] (manifest says 9-bit → drift)", m_K4))


# ---- C19: M01 §8 producer sink rows ----
def m_K5(r):  # delete ALL M01 §8 sink rows → parsed<16 (vacuous) → C19
    f = M01_MAS_F(r)
    txt = f.read_text()
    txt = re.sub(r"(?m)^\| M\d{2} .*first_fault.*\|\s*$\n?", "", txt)
    f.write_text(txt)
MUT.append(("K5", "C19", "delete ALL M01 §8 producer sink rows (anti-vacuity)", m_K5))


def m_K6(r):  # delete a SINGLE M01 §8 sink row (M17) → 15<16 + missing bundle → C19
    _sub(M01_MAS_F(r),
         "| M17 `m17_first_fault_*_o` | LEG_DFT | scan/functional | `m17_first_fault_ack_i` | u_ff_cdc_dft |\n",
         "")
MUT.append(("K6", "C19", "delete a single M01 §8 sink row (M17 bundle)", m_K6))


# ---- C20: envelope field-by-field cross-authority (not sum-only) ----
def m_K7(r):  # M01 §7 envelope total 168→152 → C20
    _sub(M01_MAS_F(r),
         "= 16 + 32 + 8 + 8 + 64 + 32 + 8 = **168**",
         "= 16 + 32 + 8 + 8 + 64 + 32 + 8 = **152**")
MUT.append(("K7", "C20", "M01 §7 envelope arithmetic 168→152", m_K7))


def m_K8(r):  # swap two equal-width envelope fields in M01 §7 (fault_code↔requester_id, 8-bit each) → C20
    _sub(M01_MAS_F(r),
         "fault_code[119:112], requester_id[111:104]",
         "requester_id[119:112], fault_code[111:104]")
MUT.append(("K8", "C20", "M01 §7 swap fault_code↔requester_id (both 8-bit; sum preserved)", m_K8))


# ---- C21: M05 §12/§13 derived set-equality ----
def m_K9(r):  # restore withdrawn 0x34 into M05 §12.1 live decode → C21
    _sub(M05_MAS_F(r),
         "| `0x33` | protocol | AXI_UNEXPECTED_RESPONSE | M08 |\n",
         "| `0x33` | protocol | AXI_UNEXPECTED_RESPONSE | M08 |\n| `0x34` | protocol | AXI_ORPHAN_W_BEAT | M10 |\n")
MUT.append(("K9", "C21", "restore withdrawn 0x34 into M05 §12.1 live decode", m_K9))


def m_K10(r):  # delete a live code (0x66) from M05 §12.1 → set-equality break → C21
    _sub(M05_MAS_F(r),
         "| `0x66` | availability | CTRL_DRAIN_STUCK | M06 |\n",
         "")
MUT.append(("K10", "C21", "delete live 0x66 from M05 §12.1 (missing vs error_code.yaml)", m_K10))


# ---- C22: current_epoch driver graph (forward + reverse) ----
def m_K11(r):  # point M03 epoch input source at M05 → C22 reverse attribution
    mas = _glob_mas(r, "M03")
    _sub(mas, "| M02 | broadcast current_epoch", "| M05 | broadcast current_epoch")
MUT.append(("K11", "C22", "M03 current_epoch input source M02→M05", m_K11))


def m_K12(r):  # point M08 epoch input source at ghost M99 → C22 reverse attribution
    mas = _glob_mas(r, "M08")
    _sub(mas, "M02 (clk_gpgpu-synced current_epoch)", "M99 (clk_gpgpu-synced current_epoch)")
MUT.append(("K12", "C22", "M08 current_epoch input source M02→M99 (ghost)", m_K12))


def m_K13(r):  # delete M14 consumer row from M02 §7 → reverse-incompleteness → C22
    _sub(M02_MAS_F(r),
         "| M14 dram_stack_controller | clk_mem | `current_epoch_i[15:0]` | M02 → top epoch bus → M14 (Domain 1) | Yes — 2ff in clk_mem (C3H F-03 event-epoch source) |\n",
         "")
MUT.append(("K13", "C22", "delete M14 consumer row from M02 §7 (M14 still has epoch input → reverse-incomplete)", m_K13))


# --------------------------------------------------------------------------
# C3M (G-C3L-1 / G-C3L-4) mutations: prove C23 now live-cross-verifies EVERY
# manifest entry, not just M03/M07. Each targets the NEWLY-covered M11 entry or
# another non-M03/M07 counter (M13) — the exact blind spot G-C3L-4 named.
# --------------------------------------------------------------------------
M11_FSM_F = lambda r: r / "mas" / "M11_hipi_endpoint" / "FSM.md"


def m_K14(r):  # manifest M11 width 14→13 → 2^13=8192 not > 8192 → dead-counter → C23
    _sub(MAN(r),
         "counter_reg: link_down_recovery_count_q\n    counter_direction: up\n    width_bits: 14",
         "counter_reg: link_down_recovery_count_q\n    counter_direction: up\n    width_bits: 13")
MUT.append(("K14", "C23", "manifest M11 link_down_recovery_count_q width 14→13 (2^13=8192 not > 8192, dead-counter — proves M11 entry in-scope)", m_K14))


def m_K15(r):  # manifest M11 comparator >=→== → up-counter '==' → C23
    _sub(MAN(r),
         'threshold_expr: "LINK_DOWN_RECOVERY_TIMEOUT (14\'d8192 clk_hipi cycles = 16.384 us @ 500 MHz); starts at 0 on LINK_DOWN entry, +1 per clk_hipi w/o recovery"\n    comparator: ">="',
         'threshold_expr: "LINK_DOWN_RECOVERY_TIMEOUT (14\'d8192 clk_hipi cycles = 16.384 us @ 500 MHz); starts at 0 on LINK_DOWN entry, +1 per clk_hipi w/o recovery"\n    comparator: "=="')
MUT.append(("K15", "C23", "manifest M11 comparator >=→== (dead-counter compare form on the new entry)", m_K15))


def m_K16(r):  # live M11 [13:0]→[12:0] while manifest still 14-bit → live-vs-manifest drift → C23
    for fn in ("MAS.md", "FSM.md", "verification.md", "tasks.md"):
        p = r / "mas" / "M11_hipi_endpoint" / fn
        if p.exists():
            t = p.read_text()
            if "link_down_recovery_count_q[13:0]" in t:
                p.write_text(t.replace("link_down_recovery_count_q[13:0]", "link_down_recovery_count_q[12:0]"))
MUT.append(("K16", "C23", "live M11 link_down_recovery_count_q[13:0]→[12:0] (manifest says 14-bit → drift; THE G-C3L-4 generalized-live teeth)", m_K16))


def m_K17(r):  # inject a LIVE non-prose dead-signature `== 14'd8192` into M11 FSM → C23 negative dead-sig
    _sub(M11_FSM_F(r),
         "| assert_m11_link_down_timeout_to_fatal |\n",
         "| assert_m11_link_down_timeout_to_fatal |\n| EXTRA | link_down_recovery_count_q == 14'd8192 forces the exit | FATAL | injected active row |\n")
MUT.append(("K17", "C23", "inject LIVE dead-signature 'link_down_recovery_count_q == 14'd8192' on a non-prose M11 line", m_K17))


def m_K18(r):  # live M13 [5:0]→[4:0] while manifest still 6-bit → drift on ANOTHER non-M03/M07 counter → C23
    for fn in ("MAS.md", "FSM.md", "datapath.md", "verification.md", "tasks.md"):
        p = r / "mas" / "M13_hipi_ctrl_cdc_bridge" / fn
        if p.exists():
            t = p.read_text()
            if "epoch_drain_count_q[5:0]" in t:
                p.write_text(t.replace("epoch_drain_count_q[5:0]", "epoch_drain_count_q[4:0]"))
MUT.append(("K18", "C23", "live M13 epoch_drain_count_q[5:0]→[4:0] (manifest says 6-bit → drift; generality across modules)", m_K18))


# --------------------------------------------------------------------------
# Driver
# --------------------------------------------------------------------------
def main() -> int:
    # 0) baseline: unmutated copy must PASS.
    base = _copy_design()
    try:
        rc, rep = _run_gate(base)
        base_fails = _failing_checks(rep)
        if rc != 0 or base_fails:
            print(f"BASELINE FAIL: unmutated copy did not pass (rc={rc}, fails={sorted(base_fails)})")
            return 2
        print(f"baseline: unmutated copy PASS ({len(rep.get('checks', []))} checks)")
    finally:
        shutil.rmtree(base, ignore_errors=True)

    caught = 0
    missed = []
    for mid, expect, desc, fn in MUT:
        root = _copy_design()
        try:
            try:
                fn(root)
            except Exception as e:  # noqa: BLE001
                print(f"  [{mid}] MUTATOR ERROR: {e}")
                missed.append((mid, expect, f"mutator error: {e}"))
                continue
            rc, rep = _run_gate(root)
            fails = _failing_checks(rep)
            hit = rc != 0 and expect in fails
            status = "caught" if hit else "MISSED"
            print(f"  [{mid:4}] expect {expect:4} → rc={rc} fails={sorted(fails) or '[]'}  {status}  ({desc})")
            if hit:
                caught += 1
            else:
                missed.append((mid, expect, f"rc={rc} fails={sorted(fails)}"))
        finally:
            shutil.rmtree(root, ignore_errors=True)

    total = len(MUT)
    print(f"\nMUTATION SUITE: {caught}/{total} caught")
    if missed:
        print("MISSED / mispredicted:")
        for mid, expect, got in missed:
            print(f"  {mid}: expected {expect}, {got}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
