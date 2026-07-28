#!/usr/bin/env python3
"""Semantic-contract gate for gpgpu_chiplets (G3 Round C3E, M-B closure).

Deterministic machine-readable checks that verify_mas_outputs.py (hash-only
freshness) CANNOT see. A green freshness light means "bytes unchanged since the
recorded sha256"; it says NOTHING about whether those bytes parse, whether the
M13 CDC packet field-sums are internally consistent, or whether AXI fields are
conserved bidirectionally across the CDC-04 boundary. This gate closes that gap.

Scope of checks (all deterministic, no EDA license):
  C1  every *.yaml / *.yml under the design tree parses (yaml.safe_load)
  C2  M13 packet field-sums: request == 120, response == 51 (from interface YAML)
  C3  M13 instantiates TWO cbb_req_ack_sync mailboxes with DataWidth 120 and 51
  C4  AXI field bidirectional conservation across CDC-04:
        - WSTRB[3:0] present in the forward request (M-A: not replaced by WR+rsv)
        - RDATA[31:0] present in the reverse response (H-A: real read return path)
        - direction flags is_write (request) / is_read (response) present
  C5  64->32 narrowing boundary: pa[63:32]==0 guard qualified at exactly one
      documented boundary (M06 ingress) before any 32-bit narrowing
  C6  epoch is 16-bit in BOTH mailboxes; the legacy 2-bit reset_epoch_o is NOT
      an active M13 port (L-B); epoch field width unique (16) across the contract
  C7  RDL (system_registers.rdl) elaborates zero-error (systemrdl-compiler)
  C8  request addr[63:0]/prot[2:0] width-anchored (M-02 Round C3F): a field swap
      that preserves the 120-bit sum but corrupts addr/prot is now caught
  C9  first_fault_event conservation (H-01 Round C3F): the 6-field payload sums
      to 152, every producer leg presents its ports, and EVERY RDL FIRST_FAULT_*
      field with we=True is named by a producer source (no orphan next-value input)

Exit code 0 == gate PASS (all checks ok); 1 == gate FAIL (>=1 check failed);
2 == gate ERROR (harness/tooling problem, e.g. missing file). Emits a
machine-readable evidence JSON to scripts/../mas/semantic_contract_gate_evidence.json
(path overridable with --out) that the main agent folds into mas.json outputs[].

This script lives in the DESIGN tree (designs/gpgpu_chiplets/scripts/), NOT under
.claude/** — it is design-owned evidence, not harness config.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

# Design root = parent of this script's scripts/ dir.
# Overridable via BB_SEMGATE_DESIGN_ROOT (or --design-root) so the negative-mutation
# harness can point the gate at a /tmp copy of the design subtree without copying the
# script itself. When the override is UNSET the behavior is byte-identical to before
# (parent of scripts/). Everything the gate reads lives under mas/ or arch_spec/.
_DEFAULT_DESIGN_ROOT = Path(__file__).resolve().parent.parent
DESIGN_ROOT = Path(os.environ.get("BB_SEMGATE_DESIGN_ROOT") or _DEFAULT_DESIGN_ROOT).resolve()
IFACE_YAML = DESIGN_ROOT / "mas" / "interfaces" / "axi4_lite_32.yaml"
M13_DIR = DESIGN_ROOT / "mas" / "M13_hipi_ctrl_cdc_bridge"
M06_MAS = DESIGN_ROOT / "mas" / "M06_ctrl_ingress_mux" / "MAS.md"
RDL_FILE = DESIGN_ROOT / "arch_spec" / "REG" / "system_registers.rdl"
FIRST_FAULT_YAML = DESIGN_ROOT / "mas" / "interfaces" / "first_fault_event.yaml"
ERROR_CODE_YAML = DESIGN_ROOT / "arch_spec" / "ID" / "error_code.yaml"
M05_TASKS = DESIGN_ROOT / "mas" / "M05_system_csr" / "tasks.md"
M05_DATAPATH = DESIGN_ROOT / "mas" / "M05_system_csr" / "datapath.md"

# Frozen expected values (the C3E pinned contract).
EXPECT_REQUEST_SUM = 120
EXPECT_RESPONSE_SUM = 51
EXPECT_EPOCH_WIDTH = 16
# C3F: forward-request address/prot widths (M-02: anchor the AXI address path, not
# just the total field-sum — a 64<->prot swap keeps the sum but corrupts the bus).
EXPECT_ADDR_WIDTH = 64
EXPECT_PROT_WIDTH = 3
# C3F H-01: first_fault_event payload width (6 fields, all but VALID).
EXPECT_FIRST_FAULT_PAYLOAD_SUM = 152
# C3G H-01.B: transport envelope = payload(152) + event_epoch(16).
EXPECT_ENVELOPE_WIDTH = 168
EXPECT_HELPER_BLOCK = "m01_first_fault_aggregator"
# C3H: the 5 named cross-domain CDC fan-in instances (in M01), each DataWidth=168.
EXPECT_CDC_INSTANCES = (
    "u_ff_cdc_gpgpu",
    "u_ff_cdc_mem",
    "u_ff_cdc_hipi",
    "u_ff_cdc_dft",
    "u_ff_sync_clk",
)
EXPECT_CDC_DATA_WIDTH = 168
MODULE_TREE = DESIGN_ROOT / "mas" / "module_tree.md"
# C3H: canonical envelope field layout — each field's exact [hi:lo] + width. A
# same-sum field swap that corrupts a boundary must be caught (C12), not just the sum.
EXPECT_ENVELOPE_FIELDS = {
    "event_epoch":     (167, 152, 16),
    "launch_sequence": (151, 120, 32),
    "fault_code":      (119, 112, 8),
    "requester_id":    (111, 104, 8),
    "address":         (103, 40, 64),
    "syndrome":        (39, 8, 32),
    "reset_cause":     (7, 0, 8),
}
# C3G H-01.B: FIRST_FAULT_VALID is the M05-FSM-set VALID bit. It maps to NO payload
# slice (VALID is independent of the 152-bit payload), so it is CORRECTLY unsourced
# and is allow-listed out of the orphan check. The OTHER 7 we-registers MUST each be
# named by a csr_record.fields[].rdl_field entry.
FIRST_FAULT_VALID_REG = "FIRST_FAULT_VALID"
EXPECT_FIRST_FAULT_WE_COUNT = 8  # VALID + the 7 payload-sourced registers

# --------------------------------------------------------------------------
# C3K G3 (Worker C) — new authority paths + expected maps for C19..C23.
# --------------------------------------------------------------------------
M01_MAS = DESIGN_ROOT / "mas" / "M01_gpgpu_chiplet_top" / "MAS.md"
M05_MAS = DESIGN_ROOT / "mas" / "M05_system_csr" / "MAS.md"
REQUESTER_ID_YAML = DESIGN_ROOT / "arch_spec" / "ID" / "requester_id_map.yaml"
COUNTER_MANIFEST = DESIGN_ROOT / "arch_spec" / "SYS" / "counter_validation_manifest.yaml"
# The 6 payload fields = the envelope minus event_epoch. Each maps to a payload
# [hi:lo] slice within [151:0] (the 152-bit CSR record) and to a named RDL register.
EXPECT_PAYLOAD_FIELDS = {
    name: (hi, lo, w) for name, (hi, lo, w) in EXPECT_ENVELOPE_FIELDS.items()
    if name != "event_epoch"
}
EXPECT_PAYLOAD_SUM = EXPECT_FIRST_FAULT_PAYLOAD_SUM  # 152
# field -> the RDL FIRST_FAULT register(s) that carry it + expected total width.
EXPECT_RDL_FIELD_REGS = {
    "launch_sequence": (["FIRST_FAULT_SEQ"], 32),
    "fault_code":      (["FIRST_FAULT_CODE"], 8),
    "requester_id":    (["FIRST_FAULT_REQID"], 8),
    "address":         (["FIRST_FAULT_ADDR_LO", "FIRST_FAULT_ADDR_HI"], 64),
    "syndrome":        (["FIRST_FAULT_SYNDROME"], 32),
    "reset_cause":     (["FIRST_FAULT_RESET_CAUSE"], 8),
}
# C22: M02 is the SOLE system-epoch owner (its current_epoch_o output). Every
# module current_epoch*_i input MUST attribute to this driver.
EXPECT_EPOCH_OWNER = "M02"


def _sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


class Check:
    """One gate check with a typed result. status in {ok, fail, error}."""

    def __init__(self, cid: str, title: str):
        self.cid = cid
        self.title = title
        self.status = "error"  # fail-closed default
        self.detail = "not run"
        self.evidence: dict = {}

    def ok(self, detail: str, **evidence):
        self.status = "ok"
        self.detail = detail
        self.evidence = evidence
        return self

    def fail(self, detail: str, **evidence):
        self.status = "fail"
        self.detail = detail
        self.evidence = evidence
        return self

    def err(self, detail: str, **evidence):
        self.status = "error"
        self.detail = detail
        self.evidence = evidence
        return self

    def to_dict(self) -> dict:
        return {
            "check_id": self.cid,
            "title": self.title,
            "status": self.status,
            "detail": self.detail,
            "evidence": self.evidence,
        }


# --------------------------------------------------------------------------
# C1 — every YAML under the design tree parses
# --------------------------------------------------------------------------
def check_yaml_parse() -> Check:
    c = Check("C1", "all design YAML parses (yaml.safe_load)")
    try:
        import yaml
    except ImportError as e:
        return c.err(f"PyYAML not importable: {e}")
    yaml_files = sorted(
        p for p in DESIGN_ROOT.rglob("*.y*ml") if p.suffix in (".yaml", ".yml")
    )
    if not yaml_files:
        return c.err("no YAML files found under design root")
    failures = []
    for p in yaml_files:
        try:
            with p.open() as fh:
                yaml.safe_load(fh)
        except Exception as e:  # noqa: BLE001 - want every parse error
            failures.append({"file": str(p.relative_to(DESIGN_ROOT)), "error": str(e).splitlines()[0]})
    if failures:
        return c.fail(
            f"{len(failures)}/{len(yaml_files)} YAML files fail to parse",
            checked=len(yaml_files),
            failures=failures,
        )
    return c.ok(f"all {len(yaml_files)} YAML files parse", checked=len(yaml_files))


def _load_iface() -> dict:
    import yaml

    with IFACE_YAML.open() as fh:
        return yaml.safe_load(fh)


# --------------------------------------------------------------------------
# C2 — M13 packet field-sums: request==120, response==51
# --------------------------------------------------------------------------
def check_field_sums() -> Check:
    c = Check("C2", "M13 packet field-sums (request==120, response==51)")
    try:
        doc = _load_iface()
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {IFACE_YAML.name}: {e}")

    req = doc.get("request_mailbox")
    rsp = doc.get("response_mailbox")
    if not isinstance(req, dict) or not isinstance(rsp, dict):
        return c.fail("request_mailbox / response_mailbox blocks missing from active contract")

    problems = []
    ev = {}
    for label, block, declared_key, expect in (
        ("request", req, "field_sum", EXPECT_REQUEST_SUM),
        ("response", rsp, "field_sum", EXPECT_RESPONSE_SUM),
    ):
        fields = block.get("fields") or {}
        computed = sum(int(v) for v in fields.values())
        declared = block.get(declared_key)
        ev[f"{label}_fields"] = fields
        ev[f"{label}_computed_sum"] = computed
        ev[f"{label}_declared_sum"] = declared
        if computed != expect:
            problems.append(f"{label}: field values sum to {computed}, expected {expect}")
        if declared != expect:
            problems.append(f"{label}: declared field_sum={declared}, expected {expect}")

    acw = doc.get("active_contract_widths") or {}
    ev["active_contract_widths"] = acw
    if acw.get("request") != EXPECT_REQUEST_SUM or acw.get("response") != EXPECT_RESPONSE_SUM:
        problems.append(f"active_contract_widths={acw}, expected {{request:120, response:51}}")

    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok("request sum=120 and response sum=51 (computed==declared==active)", **ev)


# --------------------------------------------------------------------------
# C3 — M13 instantiates TWO cbb_req_ack_sync with DataWidth 120 and 51
# --------------------------------------------------------------------------
def check_dual_mailbox() -> Check:
    c = Check("C3", "M13 dual cbb_req_ack_sync (DataWidth 120 + 51)")
    fsm = M13_DIR / "FSM.md"
    if not fsm.exists():
        return c.err(f"missing {fsm}")
    text = fsm.read_text()
    # Find DataWidth=NNN tokens near cbb_req_ack_sync mentions.
    widths = set(int(m) for m in re.findall(r"DataWidth\s*=\s*(\d+)", text))
    n_cbb = len(re.findall(r"cbb_req_ack_sync", text))
    ev = {"datawidths_found": sorted(widths), "cbb_req_ack_sync_mentions": n_cbb}
    missing = {EXPECT_REQUEST_SUM, EXPECT_RESPONSE_SUM} - widths
    if missing:
        return c.fail(
            f"M13 FSM missing cbb_req_ack_sync DataWidth {sorted(missing)}; found {sorted(widths)}",
            **ev,
        )
    if n_cbb < 2:
        return c.fail(f"expected >=2 cbb_req_ack_sync mentions, found {n_cbb}", **ev)
    return c.ok("both request(120) and response(51) mailboxes present in FSM", **ev)


# --------------------------------------------------------------------------
# C4 — AXI field bidirectional conservation across CDC-04
# --------------------------------------------------------------------------
def check_field_conservation() -> Check:
    c = Check("C4", "AXI field bidirectional conservation (WSTRB fwd, RDATA rev)")
    try:
        doc = _load_iface()
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {IFACE_YAML.name}: {e}")
    req_fields = (doc.get("request_mailbox") or {}).get("fields") or {}
    rsp_fields = (doc.get("response_mailbox") or {}).get("fields") or {}
    problems = []
    # M-A: WSTRB must be transported in the forward request, width 4.
    if req_fields.get("wstrb") != 4:
        problems.append(f"forward request wstrb width={req_fields.get('wstrb')} (expected 4; M-A)")
    # H-A: RDATA must be transported in the reverse response, width 32.
    if rsp_fields.get("rdata") != 32:
        problems.append(f"reverse response rdata width={rsp_fields.get('rdata')} (expected 32; H-A)")
    # direction flags
    if req_fields.get("is_write") != 1:
        problems.append("forward request missing is_write[0] direction flag")
    if rsp_fields.get("is_read") != 1:
        problems.append("reverse response missing is_read[0] direction flag")
    # wdata conserved forward, resp conserved reverse
    if req_fields.get("wdata") != 32:
        problems.append(f"forward request wdata width={req_fields.get('wdata')} (expected 32)")
    if rsp_fields.get("resp") != 2:
        problems.append(f"reverse response resp width={rsp_fields.get('resp')} (expected 2)")
    ev = {"request_fields": req_fields, "response_fields": rsp_fields}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok("WSTRB[3:0] fwd + RDATA[31:0] rev + direction flags all conserved", **ev)


# --------------------------------------------------------------------------
# C5 — 64->32 narrowing boundary qualified at exactly one documented point
# --------------------------------------------------------------------------
def check_narrowing_boundary() -> Check:
    c = Check("C5", "64->32 PA narrowing guarded at M06 ingress before truncation")
    if not M06_MAS.exists():
        return c.err(f"missing {M06_MAS}")
    text = M06_MAS.read_text()
    has_guard = bool(re.search(r"pa\[63:32\]\s*==\s*0", text))
    has_decerr = "DECERR" in text and "pa_hi_violation_o" in text
    ev = {"pa_hi_guard_present": has_guard, "decerr_and_violation_port": has_decerr}
    if not (has_guard and has_decerr):
        return c.fail(
            "M06 ingress must guard pa[63:32]==0 with DECERR + pa_hi_violation_o before narrowing",
            **ev,
        )
    return c.ok("pa[63:32]==0 guarded at M06 ingress (DECERR + first-fault) before 32-bit narrowing", **ev)


# --------------------------------------------------------------------------
# C6 — epoch 16-bit in both mailboxes; legacy 2-bit reset_epoch_o not active
# --------------------------------------------------------------------------
def check_epoch_uniqueness() -> Check:
    c = Check("C6", "epoch 16-bit in both mailboxes; legacy 2-bit reset_epoch_o purged")
    try:
        doc = _load_iface()
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {IFACE_YAML.name}: {e}")
    req_fields = (doc.get("request_mailbox") or {}).get("fields") or {}
    rsp_fields = (doc.get("response_mailbox") or {}).get("fields") or {}
    problems = []
    if req_fields.get("epoch") != EXPECT_EPOCH_WIDTH:
        problems.append(f"request epoch width={req_fields.get('epoch')} (expected 16)")
    if rsp_fields.get("epoch") != EXPECT_EPOCH_WIDTH:
        problems.append(f"response epoch width={rsp_fields.get('epoch')} (expected 16)")
    # L-B: the legacy 2-bit reset_epoch_o must not be an ACTIVE M13 port.
    # An ACTIVE port is declared as a Markdown port-table row: a line that (after
    # optional whitespace) starts with '|', names reset_epoch_o, and carries a
    # direction cell (in/out). Provenance is by project convention '>'-quoted
    # blockquote, OR prose carrying an explicit removal token. Both are NOT active.
    m13_mas = (M13_DIR / "MAS.md")
    removal_tokens = ("withdraw", "tombstone", "removed", "remove", "delete",
                      "legacy", "provenance", "superseded", "no active consumer")
    active_legacy = []
    if m13_mas.exists():
        for i, line in enumerate(m13_mas.read_text().splitlines(), 1):
            if "reset_epoch_o" not in line:
                continue
            stripped = line.lstrip()
            if stripped.startswith(">"):
                continue  # blockquote == provenance container (project convention)
            low = line.lower()
            is_port_row = bool(re.match(r"\|\s*`?reset_epoch_o", stripped)) and re.search(
                r"\|\s*(in|out)\b", low
            )
            if is_port_row:
                active_legacy.append({"line": i, "text": stripped[:120], "why": "port-table row"})
            elif not any(t in low for t in removal_tokens):
                active_legacy.append({"line": i, "text": stripped[:120], "why": "prose w/o removal token"})
    ev = {
        "request_epoch": req_fields.get("epoch"),
        "response_epoch": rsp_fields.get("epoch"),
        "active_legacy_reset_epoch_o_refs": active_legacy,
    }
    if active_legacy:
        problems.append(f"legacy 2-bit reset_epoch_o still referenced as active in M13 MAS ({len(active_legacy)} lines)")
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok("epoch is 16-bit in both mailboxes; no active legacy reset_epoch_o in M13", **ev)


# --------------------------------------------------------------------------
# C7 — RDL elaborates zero-error
# --------------------------------------------------------------------------
def check_rdl_elaborate() -> Check:
    c = Check("C7", "system_registers.rdl elaborates zero-error")
    if not RDL_FILE.exists():
        return c.err(f"missing {RDL_FILE}")
    try:
        from systemrdl import RDLCompiler
    except ImportError as e:
        return c.err(f"systemrdl-compiler not importable: {e}")
    try:
        rdlc = RDLCompiler()
        rdlc.compile_file(str(RDL_FILE))
        root = rdlc.elaborate()
    except Exception as e:  # noqa: BLE001
        return c.fail(f"RDL elaboration error: {str(e).splitlines()[0]}")

    # Count fields as a stability signal.
    from systemrdl.node import FieldNode

    n_fields = 0

    def _walk(node):
        nonlocal n_fields
        for ch in node.children():
            if isinstance(ch, FieldNode):
                n_fields += 1
            _walk(ch)

    _walk(root.top)
    return c.ok(f"RDL elaborates zero-error ({n_fields} fields)", field_count=n_fields)


# --------------------------------------------------------------------------
# C8 — request addr/prot widths anchored (M-02: sum-only is not enough)
# --------------------------------------------------------------------------
def check_addr_prot_anchor() -> Check:
    c = Check("C8", "request addr[63:0]/prot[2:0] width-anchored (M-02)")
    try:
        doc = _load_iface()
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {IFACE_YAML.name}: {e}")
    req_fields = (doc.get("request_mailbox") or {}).get("fields") or {}
    problems = []
    if req_fields.get("addr") != EXPECT_ADDR_WIDTH:
        problems.append(f"request addr width={req_fields.get('addr')} (expected {EXPECT_ADDR_WIDTH})")
    if req_fields.get("prot") != EXPECT_PROT_WIDTH:
        problems.append(f"request prot width={req_fields.get('prot')} (expected {EXPECT_PROT_WIDTH})")
    ev = {"request_addr": req_fields.get("addr"), "request_prot": req_fields.get("prot")}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok("request addr==64 and prot==3 anchored (a same-sum field swap is now caught)", **ev)


def _module_mas_text(module_id: str):
    """Return the concatenated MAS.md (+ tasks.md if present) text of a canonical
    module M##, resolving the M##_* dir by glob. None if not found. Used by C9 to
    verify a producer's first-fault ports are real active port-table rows."""
    if not module_id:
        return None
    matches = sorted((DESIGN_ROOT / "mas").glob(f"{module_id}_*"))
    if not matches:
        return None
    parts = []
    for base in matches:
        for fn in ("MAS.md", "tasks.md"):
            p = base / fn
            if p.exists():
                parts.append(p.read_text())
    return "\n".join(parts) if parts else None


def _active_port_row(mas_text: str, port_name: str, want_dir: str) -> bool:
    """True iff mas_text has an ACTIVE Markdown port-table row naming port_name with
    a direction cell matching want_dir (in/out; 'in/out' bidir counts for either).
    A '>'-blockquote (provenance) or ~~strikethrough~~ (tombstone) row is NOT active.
    Tolerates Markdown emphasis (**bold**/`code`) and a [MSB:LSB] width suffix on the
    port name (the port table uses e.g. `| **m09_first_fault_code_gpgpu_o[7:0]** |`)."""
    want = want_dir.lower()
    for line in mas_text.splitlines():
        stripped = line.lstrip()
        if not stripped.startswith("|"):
            continue  # only Markdown port-table rows count as active
        if port_name not in line:
            continue
        if f"~~`{port_name}`~~" in line or f"~~{port_name}~~" in line:
            continue  # tombstoned
        # The first cell (port column) must be the port name, possibly wrapped in
        # ** / ` emphasis and optionally carrying a [hi:lo] width suffix. Strip the
        # leading '|' and any emphasis/backticks, then require the cell to START
        # with the exact port name followed by a boundary (emphasis close, width
        # bracket, comma, or the next cell pipe).
        first_cell = stripped[1:].split("|", 1)[0]
        cell_clean = first_cell.replace("*", "").replace("`", "").strip()
        if not (cell_clean == port_name or cell_clean.startswith(port_name + "[")
                or cell_clean.startswith(port_name + ",")):
            continue
        low = line.lower()
        # direction cell: one of the pipe-separated cells is exactly in / out / in/out
        # (after stripping emphasis/backticks/whitespace).
        dirs = set()
        for cell in low.split("|"):
            ct = cell.replace("*", "").replace("`", "").strip()
            if ct in ("in", "out", "in/out", "out/in"):
                dirs.add("in" if ct == "in" else "out" if ct == "out" else "both")
        if "both" in dirs or want in dirs:
            return True
    return False


# --------------------------------------------------------------------------
# C9 — first_fault_event conservation (H-01, correctness-core in C3H):
#   (a) the 6 payload fields sum to 152 (computed == declared)
#   (b) every producer leg presents its payload ports; fill fields have owners
#   (c) RDL cross-check — key on the REGISTER instance name (ch.parent.inst_name),
#       NOT the FieldNode name (every field is named `data`, so the pre-C3G
#       field-keyed walk was VACUOUS and always matched 0 → could never fail).
#       Collect the 8 FIRST_FAULT_* we-REGISTERS. FIRST_FAULT_VALID is the
#       M05-FSM-set VALID bit (maps to no payload slice → correctly unsourced,
#       allow-listed). The other 7 MUST each be named by a csr_record.fields[].
#       rdl_field entry (ADDR_LO+ADDR_HI both covered by the address field's
#       rdl_field list). A collected count of 0 is a HARD FAIL (walk-not-vacuous
#       self-check). Any of the 7 unsourced → fail.
# --------------------------------------------------------------------------
def check_first_fault_event() -> Check:
    c = Check("C9", "first_fault_event 152-bit payload conserved; every RDL FIRST_FAULT we-register sourced (H-01, non-vacuous)")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    rec = (ff or {}).get("csr_record") or {}
    fields = rec.get("fields") or {}
    problems = []
    # (a) payload sum.
    computed = sum(int(v.get("width", 0)) for v in fields.values())
    declared = rec.get("payload_width_bits")
    if computed != EXPECT_FIRST_FAULT_PAYLOAD_SUM:
        problems.append(f"payload fields sum to {computed}, expected {EXPECT_FIRST_FAULT_PAYLOAD_SUM}")
    if declared != EXPECT_FIRST_FAULT_PAYLOAD_SUM:
        problems.append(f"declared payload_width_bits={declared}, expected {EXPECT_FIRST_FAULT_PAYLOAD_SUM}")

    # (b) every producer leg presents its payload ports AS REAL ACTIVE PORT-TABLE
    # ROWS in the owning module's MAS.md (C3H F-04 correctness-core: the pre-C3H
    # gate only checked that the YAML dict had 5 KEYS, so a deleted/renamed/
    # wrong-direction module port passed green). We now OPEN each producer module
    # and grep for an active `| `name` | ... | out |` row (or `in` for ack). Both
    # the standard single-bundle `ports:` shape and the F-05 dual-domain split
    # (`ports_gpgpu`/`ports_mem`/`ports_hipi`, each additionally carrying `ack`)
    # are handled. Missing/misnamed/wrong-direction = FAIL.
    legs = (ff or {}).get("producer_legs") or []
    if not legs:
        problems.append("no producer_legs declared (H-01: payload would be un-sourceable)")
    # event_epoch is REQUIRED per producer (F-03: every leg has a real epoch source).
    out_ports = {"valid", "code", "reqid", "addr", "syndrome"}
    port_checks = 0  # non-vacuity self-check on the port grep
    for leg in legs:
        mod = leg.get("module")
        mas_text = _module_mas_text(mod)
        if mas_text is None:
            problems.append(f"leg {mod}: cannot open its MAS.md to verify ports")
            continue
        # Gather the port-bundle dict(s): standard `ports`, or split ports_<side>.
        bundles = []
        if isinstance(leg.get("ports"), dict):
            bundles.append(("ports", leg["ports"]))
        for side_key in ("ports_gpgpu", "ports_mem", "ports_hipi"):
            if isinstance(leg.get(side_key), dict):
                bundles.append((side_key, leg[side_key]))
        if not bundles:
            problems.append(f"leg {mod}: no ports/ports_<side> bundle declared")
            continue
        split = bool(leg.get("dual_domain_split"))
        for bname, bundle in bundles:
            # Required output ports + event_epoch; split bundles also require ack.
            missing_keys = out_ports - set(bundle.keys())
            if "event_epoch" not in bundle:
                # event_epoch may be named implicitly; require an explicit port for
                # a split bundle, warn-as-fail for standard bundles that omit it.
                missing_keys = missing_keys | {"event_epoch"}
            if split and "ack" not in bundle:
                missing_keys = missing_keys | {"ack"}
            if missing_keys:
                problems.append(f"leg {mod}.{bname} missing port keys {sorted(missing_keys)}")
            # Grep every named port value in the module MAS.md as an active row.
            for role, pname in bundle.items():
                if not pname:
                    continue
                want_dir = "in" if role == "ack" else "out"
                if not _active_port_row(mas_text, pname, want_dir):
                    problems.append(
                        f"leg {mod}.{bname}: port '{pname}' ({role}) not an active "
                        f"'{want_dir}' port-table row in {mod} MAS.md"
                    )
                port_checks += 1
    # Non-vacuity self-check: the port grep MUST have examined ports. Zero means
    # the leg structure changed shape and this check silently examined nothing.
    if port_checks == 0:
        problems.append("C9 port grep examined 0 ports — vacuous (leg port structure not recognized)")
    fill = (ff or {}).get("fill_ownership") or {}
    for fillfield in ("reset_cause", "launch_sequence"):
        if not (fill.get(fillfield) or {}).get("owner"):
            problems.append(f"fill field '{fillfield}' has no named owner")

    # (c) cross-check RDL: collect the FIRST_FAULT_* we-REGISTERS by keying on the
    # register (parent) instance name — the fields themselves are all named `data`.
    rdl_we_regs = set()
    try:
        from systemrdl import RDLCompiler
        from systemrdl.node import FieldNode

        rdlc = RDLCompiler()
        rdlc.compile_file(str(RDL_FILE))
        root = rdlc.elaborate()

        def _walk(node):
            for ch in node.children():
                if isinstance(ch, FieldNode):
                    reg = ch.parent.inst_name.upper()
                    if "FIRST_FAULT" in reg and ch.get_property("we"):
                        rdl_we_regs.add(reg)
                _walk(ch)

        _walk(root.top)
    except ImportError as e:
        return c.err(f"systemrdl-compiler not importable: {e}")
    except Exception as e:  # noqa: BLE001
        return c.err(f"RDL walk failed: {str(e).splitlines()[0]}")

    # Non-vacuity self-check: a parent-keyed walk MUST find the FIRST_FAULT we-regs.
    # Zero means the walk matched nothing (e.g. reverted to the vacuous field-keyed
    # form, or the RDL lost its FIRST_FAULT registers) — that is a HARD FAIL, never
    # a silent pass.
    if len(rdl_we_regs) == 0:
        problems.append(
            "RDL walk found 0 FIRST_FAULT we-registers — walk is vacuous "
            "(must key on ch.parent.inst_name, the register, not the FieldNode 'data')"
        )

    # Collect every rdl_field name the contract claims to source (string or list).
    sourced = set()
    for v in fields.values():
        rf = v.get("rdl_field")
        if isinstance(rf, str):
            sourced.add(rf.upper())
        elif isinstance(rf, list):
            sourced.update(x.upper() for x in rf)

    # FIRST_FAULT_VALID is set by the M05 capture FSM and maps to NO payload slice —
    # it is CORRECTLY not in csr_record.fields[].rdl_field. Allow-list it out; the
    # remaining 7 payload-sourced we-registers MUST each be named.
    payload_we_regs = {r for r in rdl_we_regs if r != FIRST_FAULT_VALID_REG}
    valid_present = FIRST_FAULT_VALID_REG in rdl_we_regs
    if rdl_we_regs and not valid_present:
        problems.append(
            f"{FIRST_FAULT_VALID_REG} we-register missing from RDL (M05-FSM VALID bit)"
        )
    orphans = sorted(r for r in payload_we_regs if r not in sourced)
    if orphans:
        problems.append(
            f"RDL FIRST_FAULT we-registers with NO producer source (H-01): {orphans}"
        )
    # C3H F-04: wire up the previously-dead EXPECT_FIRST_FAULT_WE_COUNT. The RDL
    # FIRST_FAULT we-register set must have EXACTLY 8 members and equal
    # sourced ∪ {VALID} in BOTH directions — so deleting a real we-register
    # (count 8→7) or adding an unconnected one (8→9) is now caught.
    if rdl_we_regs and len(rdl_we_regs) != EXPECT_FIRST_FAULT_WE_COUNT:
        problems.append(
            f"RDL FIRST_FAULT we-register count={len(rdl_we_regs)} (expected exactly {EXPECT_FIRST_FAULT_WE_COUNT})"
        )
    expected_set = sourced | {FIRST_FAULT_VALID_REG}
    unexpected = sorted(rdl_we_regs - expected_set)
    if unexpected:
        problems.append(
            f"RDL FIRST_FAULT we-registers not in sourced∪{{VALID}} (unconnected next-value input): {unexpected}"
        )
    missing_from_rdl = sorted(expected_set - rdl_we_regs) if rdl_we_regs else []
    if missing_from_rdl:
        problems.append(
            f"contract sources a FIRST_FAULT register absent from RDL we-set: {missing_from_rdl}"
        )

    ev = {
        "payload_computed_sum": computed,
        "payload_declared_sum": declared,
        "producer_legs": [leg.get("module") for leg in legs],
        "producer_port_rows_checked": port_checks,
        "rdl_first_fault_we_registers": sorted(rdl_we_regs),
        "rdl_we_register_count": len(rdl_we_regs),
        "expected_we_count": EXPECT_FIRST_FAULT_WE_COUNT,
        "valid_bit_allow_listed": valid_present,
        "payload_we_registers": sorted(payload_we_regs),
        "contract_sourced_fields": sorted(sourced),
        "orphan_we_registers": orphans,
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"first_fault payload=152 conserved; {len(legs)} producer legs, "
        f"{port_checks} real port rows verified; "
        f"{len(rdl_we_regs)} RDL FIRST_FAULT we-registers "
        f"(VALID allow-listed, {len(payload_we_regs)} payload-sourced, 0 orphan, exact-8)",
        **ev,
    )


# --------------------------------------------------------------------------
# C10/C11 shared loaders
# --------------------------------------------------------------------------
def _norm_code(v) -> int:
    """Normalize a fault_code to int. error_code.yaml keys parse as int (0x40->64);
    first_fault_event.yaml owns_fault_codes are strings ("0x40"). Unify on int."""
    if isinstance(v, int):
        return v
    return int(str(v), 16) if str(v).lower().startswith("0x") else int(str(v))


def _load_error_code() -> dict:
    import yaml

    return yaml.safe_load(ERROR_CODE_YAML.read_text())


# --------------------------------------------------------------------------
# C10 — cross-authority completeness (anti-vacuity core, H-01.B):
#   expected authority = arch_spec/ID/error_code.yaml
#   impl side          = mas/interfaces/first_fault_event.yaml
#   These are SEPARATE files, so the gate cannot self-certify. Asserts:
#   (a) every capturable code in fault_code_numeric_map (minus 0x00 and every key
#       in fault_code_withdrawn) appears in capture_producers with >=1 owner_module
#   (b) union(producer_legs[].owns_fault_codes) == capture_producers key set
#   (c) every producer_legs[].module for an owned code is an owner_module in
#       capture_producers for that code
#   (d) aggregator_legs membership == capture_legs membership (both directions, 7 legs)
#   (e) withdrawn 0x34 appears in NEITHER capture_producers NOR any owns_fault_codes
# --------------------------------------------------------------------------
def check_cross_authority() -> Check:
    c = Check("C10", "cross-authority: error_code.yaml (expected) vs first_fault_event.yaml (impl)")
    if not ERROR_CODE_YAML.exists():
        return c.err(f"missing {ERROR_CODE_YAML}")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ec = _load_error_code()
        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load authority YAML: {e}")

    problems = []

    numeric_map = ec.get("fault_code_numeric_map") or {}
    withdrawn = {_norm_code(k) for k in (ec.get("fault_code_withdrawn") or {})}
    capture_producers = ec.get("capture_producers") or {}
    cp_codes = {_norm_code(k) for k in capture_producers}

    # capturable = every numeric-map code except 0x00 (reserved) and withdrawn.
    capturable = {
        _norm_code(k) for k in numeric_map
        if _norm_code(k) != 0x00 and _norm_code(k) not in withdrawn
    }

    # (a) every capturable code has >=1 owner in capture_producers.
    missing_from_cp = sorted(capturable - cp_codes)
    for code in missing_from_cp:
        problems.append(f"(a) capturable 0x{code:02X} absent from capture_producers")
    for code in sorted(capturable & cp_codes):
        owners = (capture_producers.get(code) or capture_producers.get(hex(code)) or {}).get("owner_modules") or []
        if not owners:
            problems.append(f"(a) capture_producers 0x{code:02X} has no owner_module")

    # Build impl-side leg → owns map.
    legs = (ff or {}).get("producer_legs") or []
    impl_owned = {}  # code(int) -> set(modules)
    for leg in legs:
        mod = leg.get("module")
        for raw in leg.get("owns_fault_codes") or []:
            code = _norm_code(raw)
            impl_owned.setdefault(code, set()).add(mod)
    impl_codes = set(impl_owned)

    # (b) union(owns_fault_codes) EQUALS capture_producers key set.
    only_impl = sorted(impl_codes - cp_codes)
    only_auth = sorted(cp_codes - impl_codes)
    for code in only_impl:
        problems.append(f"(b) 0x{code:02X} owned by a leg but absent from capture_producers authority")
    for code in only_auth:
        problems.append(f"(b) 0x{code:02X} in capture_producers but no producer_leg owns it")

    # (c) every impl leg module for a code is an owner_module in the authority.
    for code in sorted(impl_codes & cp_codes):
        auth_owners = set((capture_producers.get(code) or {}).get("owner_modules") or [])
        for mod in sorted(impl_owned[code]):
            if mod not in auth_owners:
                problems.append(
                    f"(c) 0x{code:02X}: leg module {mod} not listed as owner_module in capture_producers {sorted(auth_owners)}"
                )

    # (d) aggregator_legs membership == capture_legs membership (both directions).
    capture_legs = ec.get("capture_legs") or {}
    agg_legs = (ff or {}).get("aggregator_legs") or {}
    all_leg_ids = set(capture_legs) | set(agg_legs)
    for lid in sorted(all_leg_ids):
        exp = set((capture_legs.get(lid) or {}).get("members") or [])
        got = set((agg_legs.get(lid) or {}).get("members") or [])
        if lid not in capture_legs:
            problems.append(f"(d) leg {lid} in aggregator_legs but not in capture_legs")
        elif lid not in agg_legs:
            problems.append(f"(d) leg {lid} in capture_legs but not in aggregator_legs")
        elif exp != got:
            problems.append(
                f"(d) leg {lid} membership mismatch: capture_legs={sorted(exp)} vs aggregator_legs={sorted(got)}"
            )

    # (e) withdrawn 0x34 in NEITHER capture_producers NOR any owns_fault_codes.
    for code in sorted(withdrawn):
        if code in cp_codes:
            problems.append(f"(e) withdrawn 0x{code:02X} appears in capture_producers")
        if code in impl_codes:
            problems.append(f"(e) withdrawn 0x{code:02X} appears in a producer_leg owns_fault_codes")

    ev = {
        "capturable_count": len(capturable),
        "capture_producers_count": len(cp_codes),
        "impl_owned_count": len(impl_codes),
        "withdrawn": sorted(f"0x{x:02X}" for x in withdrawn),
        "leg_ids": sorted(all_leg_ids),
        "only_impl_codes": [f"0x{x:02X}" for x in only_impl],
        "only_auth_codes": [f"0x{x:02X}" for x in only_auth],
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"expected/impl authorities agree: {len(capturable)} capturable codes, "
        f"{len(cp_codes)} owned (both directions), {len(all_leg_ids)} legs match, "
        f"withdrawn {ev['withdrawn']} owned by nobody",
        **ev,
    )


# --------------------------------------------------------------------------
# C11 — transport envelope + implementation home + retired-port purge (H-01.B):
#   (a) aggregator.transport_envelope.width_bits == 168
#   (b) aggregator.transport_envelope.event_epoch_bits present
#   (c) aggregator.stale_epoch_drop.on_mismatch == "bounded_ack_and_drop"
#   (d) aggregator.implementation_home.helper_block == "m05_first_fault_aggregator"
#   (e) the retired 1-bit ports (m05_first_fault_local_i, m08_first_fault_valid_i)
#       do NOT appear as ACTIVE port-table rows in M05 tasks.md / datapath.md
#       (a strikethrough/tombstone/prose mention is fine; an active `| port | in/out |`
#       row is a fail).
# --------------------------------------------------------------------------
def check_envelope_and_home() -> Check:
    c = Check("C11", "168-bit envelope + m01_first_fault_aggregator home + retired 1-bit ports purged")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    problems = []
    agg = (ff or {}).get("aggregator") or {}
    env = agg.get("transport_envelope") or {}
    if env.get("width_bits") != EXPECT_ENVELOPE_WIDTH:
        problems.append(f"transport_envelope.width_bits={env.get('width_bits')} (expected {EXPECT_ENVELOPE_WIDTH})")
    if not env.get("event_epoch_bits"):
        problems.append("transport_envelope.event_epoch_bits missing (epoch must be a real transported field)")
    drop = agg.get("stale_epoch_drop") or {}
    if drop.get("on_mismatch") != "bounded_ack_and_drop":
        problems.append(f"stale_epoch_drop.on_mismatch={drop.get('on_mismatch')!r} (expected 'bounded_ack_and_drop')")
    home = agg.get("implementation_home") or {}
    if home.get("helper_block") != EXPECT_HELPER_BLOCK:
        problems.append(f"implementation_home.helper_block={home.get('helper_block')!r} (expected {EXPECT_HELPER_BLOCK!r})")

    # (e) retired 1-bit ports must not be ACTIVE port-table rows in M05 files.
    retired_ports = ("m05_first_fault_local_i", "m08_first_fault_valid_i")
    active_rows = []
    for f in (M05_TASKS, M05_DATAPATH):
        if not f.exists():
            continue
        for i, line in enumerate(f.read_text().splitlines(), 1):
            stripped = line.lstrip()
            if not stripped.startswith("|"):
                continue  # only Markdown port-table rows are "active"
            for port in retired_ports:
                # A tombstoned row wraps the port in ~~strikethrough~~; that is NOT active.
                if port in line and f"~~`{port}`~~" not in line and f"~~{port}~~" not in line:
                    # Must carry a direction cell to be a genuine active port row.
                    if re.search(r"\|\s*`?" + re.escape(port), stripped) and re.search(
                        r"\|\s*(in|out)\b", line.lower()
                    ):
                        active_rows.append(
                            {"file": f.name, "line": i, "port": port, "text": stripped[:100]}
                        )
    if active_rows:
        problems.append(
            f"retired 1-bit port(s) still ACTIVE as port-table rows in M05: "
            f"{[(r['file'], r['line'], r['port']) for r in active_rows]}"
        )

    ev = {
        "envelope_width_bits": env.get("width_bits"),
        "event_epoch_bits": env.get("event_epoch_bits"),
        "stale_epoch_on_mismatch": drop.get("on_mismatch"),
        "helper_block": home.get("helper_block"),
        "retired_active_port_rows": active_rows,
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        "envelope=168 (event_epoch_bits present), stale-drop=bounded_ack_and_drop, "
        "home=m01_first_fault_aggregator; no retired 1-bit port active in M05",
        **ev,
    )


# --------------------------------------------------------------------------
# C12 — envelope field-boundary anchor (C3H F-04/X3): parse the transport_envelope
#   layout string field-by-field and assert EACH field's exact [hi:lo] offset+width.
#   A field-swap that preserves the 168-bit sum but corrupts a boundary (e.g.
#   syndrome 32->24 + reset_cause 8->16) is now caught — sum-only is not enough.
# --------------------------------------------------------------------------
def check_envelope_fields() -> Check:
    c = Check("C12", "envelope field boundaries anchored (per-field [hi:lo]+width, not sum-only)")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")
    env = ((ff or {}).get("aggregator") or {}).get("transport_envelope") or {}
    layout = env.get("layout")
    if not isinstance(layout, str) or not layout.strip():
        return c.fail("transport_envelope.layout string missing")
    # Parse "name[hi:lo]" tokens from the layout string.
    found = {}
    for name, hi, lo in re.findall(r"([a-zA-Z_]\w*)\s*\[\s*(\d+)\s*:\s*(\d+)\s*\]", layout):
        found[name] = (int(hi), int(lo))
    problems = []
    for fname, (ehi, elo, ewidth) in EXPECT_ENVELOPE_FIELDS.items():
        if fname not in found:
            problems.append(f"envelope field '{fname}' absent from layout")
            continue
        ghi, glo = found[fname]
        gwidth = ghi - glo + 1
        if (ghi, glo) != (ehi, elo):
            problems.append(f"'{fname}' at [{ghi}:{glo}] (expected [{ehi}:{elo}])")
        elif gwidth != ewidth:
            problems.append(f"'{fname}' width {gwidth} (expected {ewidth})")
    # No overlap / no gap: the union must exactly tile [167:0].
    covered = []
    for fname, (ghi, glo) in found.items():
        if fname in EXPECT_ENVELOPE_FIELDS:
            covered.extend(range(glo, ghi + 1))
    if sorted(covered) != list(range(0, 168)):
        problems.append(
            f"envelope fields do not tile [167:0] exactly (covered {len(set(covered))} unique bits, "
            f"{len(covered)} with overlap)"
        )
    ev = {"parsed_fields": {k: list(v) for k, v in found.items()}, "expected": {k: list(v) for k, v in EXPECT_ENVELOPE_FIELDS.items()}}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok("all 7 envelope fields at exact [hi:lo]+width; union tiles [167:0] with no overlap/gap", **ev)


# --------------------------------------------------------------------------
# C13 — module_tree aggregator home + named CDC instances (C3H F-04/M5/M6):
#   (a) m01_first_fault_aggregator helper EXISTS and is under M01 (not M05)
#   (b) each of the 5 named CDC fan-in instances appears WITH DataWidth=168
#   A deleted aggregator helper [M6] or a fan-in DataWidth 168->152 [M5] is caught.
# --------------------------------------------------------------------------
def check_module_tree_home() -> Check:
    c = Check("C13", "module_tree: m01_first_fault_aggregator under M01 + 5 named CDC fan-in @DataWidth=168")
    if not MODULE_TREE.exists():
        return c.err(f"missing {MODULE_TREE}")
    text = MODULE_TREE.read_text()
    lines = text.splitlines()
    problems = []
    # (a) aggregator helper exists.
    if EXPECT_HELPER_BLOCK not in text:
        problems.append(f"{EXPECT_HELPER_BLOCK} helper block absent from module_tree.md (aggregator home deleted?)")
    # (a2) it must be under M01, not M05: find the M01 and M05 section anchors and
    # assert the helper line index falls in the M01 region.
    def _first_idx(pred):
        for i, ln in enumerate(lines):
            if pred(ln):
                return i
        return None
    idx_helper = _first_idx(lambda ln: EXPECT_HELPER_BLOCK in ln)
    idx_m01 = _first_idx(lambda ln: re.match(r"\s*M01\b", ln))
    idx_m02 = _first_idx(lambda ln: re.match(r"\s*M02\b", ln))
    if idx_helper is not None and idx_m01 is not None and idx_m02 is not None:
        if not (idx_m01 < idx_helper < idx_m02):
            problems.append(
                f"{EXPECT_HELPER_BLOCK} not located in the M01 section "
                f"(helper@{idx_helper}, M01@{idx_m01}, M02@{idx_m02})"
            )
    # (b) each named CDC instance present with DataWidth=168.
    inst_status = {}
    for inst in EXPECT_CDC_INSTANCES:
        present = inst in text
        # A DataWidth=168 must appear on (or adjacent to) a line mentioning the inst,
        # OR the inventory line that enumerates all five with a shared DataWidth=168.
        has_width = False
        for i, ln in enumerate(lines):
            if inst in ln:
                window = " ".join(lines[max(0, i - 1): i + 2])
                if re.search(r"DataWidth\s*=\s*168|data_width:\s*168", window):
                    has_width = True
                    break
        inst_status[inst] = {"present": present, "datawidth_168": has_width}
        if not present:
            problems.append(f"CDC fan-in instance '{inst}' absent from module_tree.md")
        elif not has_width:
            problems.append(f"CDC fan-in instance '{inst}' has no DataWidth=168 (regressed carrier width?)")
    ev = {"helper_block": EXPECT_HELPER_BLOCK, "cdc_instances": inst_status}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"{EXPECT_HELPER_BLOCK} under M01; all {len(EXPECT_CDC_INSTANCES)} CDC fan-in instances @DataWidth=168",
        **ev,
    )


# --------------------------------------------------------------------------
# C14 — connection graph (C3H F-04/X1): build producer->leg->CDC->M01->M05 from
#   first_fault_event.yaml + error_code.yaml + module_tree.md and assert:
#   (a) every producer bundle maps to a leg that maps to a real M01 CDC instance
#       (cross-domain) or a same-domain path — 0 dangling
#   (b) 0 cross-domain scalar reuse: a dual_domain_split module presents TWO
#       distinct per-side bundles; no single bundle spans two clock domains
#   (c) 0 undefined epoch source: every leg's bundle names an event_epoch port
#   (d) leg membership equals error_code.yaml capture_legs (redundant-leg deletion
#       [X1] is caught in both directions)
# --------------------------------------------------------------------------
def check_connection_graph() -> Check:
    c = Check("C14", "producer->leg->CDC->M01->M05 graph: 0 dangling, 0 cross-domain scalar reuse, 0 undefined epoch")
    if not FIRST_FAULT_YAML.exists() or not ERROR_CODE_YAML.exists() or not MODULE_TREE.exists():
        return c.err("missing first_fault_event.yaml / error_code.yaml / module_tree.md")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
        ec = _load_error_code()
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load authority YAML: {e}")
    tree = MODULE_TREE.read_text()
    problems = []

    cdc_insts = (ff or {}).get("aggregator_cdc_instances") or {}
    same_domain_prims = {"none_same_domain"}
    # C3H F-07/T2: every declared CDC fan-in instance must carry the full 168-bit
    # envelope — a width regression (e.g. folding LEG_HIPI onto the M13 120/51 ctrl
    # mailbox) is a real carrier defect, not just a module_tree typo.
    for iname, idef in cdc_insts.items():
        dw = (idef or {}).get("data_width")
        if dw != EXPECT_CDC_DATA_WIDTH:
            problems.append(
                f"aggregator_cdc_instances['{iname}'].data_width={dw} (expected {EXPECT_CDC_DATA_WIDTH})"
            )
    agg_legs = (ff or {}).get("aggregator_legs") or {}
    legs = (ff or {}).get("producer_legs") or []

    # (a)+(b)+(c) per producer bundle.
    bundle_count = 0
    for leg in legs:
        mod = leg.get("module")
        split = bool(leg.get("dual_domain_split"))
        # Collect (bundle_name, prim, bundle_dict) tuples.
        prim = leg.get("cdc_primitive")
        entries = []
        if isinstance(leg.get("ports"), dict):
            entries.append(("ports", prim if isinstance(prim, str) else None, leg["ports"]))
        side_map = [("ports_gpgpu", "gpgpu"), ("ports_mem", "mem"), ("ports_hipi", "hipi")]
        prim_list = prim if isinstance(prim, list) else []
        for skey, _side in side_map:
            if isinstance(leg.get(skey), dict):
                # map the side to its CDC primitive by position in the parallel lists
                p = None
                if prim_list:
                    # positional align gpgpu/hipi first, mem second per YAML convention
                    idx = 0 if skey in ("ports_gpgpu", "ports_hipi") else min(1, len(prim_list) - 1)
                    p = prim_list[idx]
                entries.append((skey, p, leg[skey]))
        if not entries:
            problems.append(f"{mod}: no bundle (ports/ports_<side>) — dangling producer")
            continue
        if split and len(entries) < 2:
            problems.append(f"{mod}: dual_domain_split but <2 side bundles (cross-domain scalar reuse risk)")
        for bname, p, bundle in entries:
            bundle_count += 1
            # (c) epoch source present.
            if "event_epoch" not in bundle:
                problems.append(f"{mod}.{bname}: no event_epoch port (undefined epoch source)")
            # (a) cross-domain bundle must name a real M01 CDC instance.
            if p and p not in same_domain_prims:
                if p not in cdc_insts:
                    problems.append(f"{mod}.{bname}: cdc_primitive '{p}' is not a declared aggregator_cdc_instances entry")
                elif p not in tree:
                    problems.append(f"{mod}.{bname}: cdc_primitive '{p}' not instantiated in module_tree.md")

    if bundle_count == 0:
        problems.append("connection graph examined 0 bundles (vacuous)")

    # (d) leg membership == capture_legs, both directions.
    capture_legs = ec.get("capture_legs") or {}
    all_ids = set(capture_legs) | set(agg_legs)
    for lid in sorted(all_ids):
        exp = set((capture_legs.get(lid) or {}).get("members") or [])
        got = set((agg_legs.get(lid) or {}).get("members") or [])
        if lid not in capture_legs:
            problems.append(f"leg {lid} in aggregator_legs but not capture_legs")
        elif lid not in agg_legs:
            problems.append(f"leg {lid} in capture_legs but not aggregator_legs")
        elif exp != got:
            problems.append(f"leg {lid} membership {sorted(got)} != capture_legs {sorted(exp)}")

    ev = {
        "producer_bundles": bundle_count,
        "cdc_instances": sorted(cdc_insts.keys()),
        "legs": sorted(all_ids),
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"graph closed: {bundle_count} producer bundles, {len(cdc_insts)} CDC instances, "
        f"{len(all_ids)} legs match capture_legs; 0 dangling / 0 cross-domain scalar / 0 undefined epoch",
        **ev,
    )


# --------------------------------------------------------------------------
# C15 — per-producer event_epoch basis + source resolves (C3I F-01/F-03/F-06):
#   For every producer_leg, the producer MAS.md must carry BOTH an active
#   `m*_first_fault_event_epoch_o` output row AND a real `current_epoch*_i` input
#   row that is the SYSTEM-epoch source it stamps. The epoch BASIS must be the
#   system clk_sys current_epoch (possibly synced into the producer domain), NOT a
#   link-local epoch. Specifically: M11 must stamp `current_epoch_hipi_i` and must
#   NOT use `link_epoch` as its first-fault event_epoch source (the C3H CRITICAL
#   F-01 defect). Dual-domain M09/M12 need a per-side current_epoch source. A
#   producer whose event_epoch output has no resolvable current_epoch input = FAIL.
#   Examined-0 producers = vacuous = FAIL.
# --------------------------------------------------------------------------
def check_producer_epoch_source() -> Check:
    c = Check("C15", "per-producer event_epoch stamped from a real SYSTEM current_epoch input (F-01/F-03/F-06); M11 not link_epoch")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    legs = (ff or {}).get("producer_legs") or []
    if not legs:
        return c.fail("no producer_legs declared — cannot verify epoch sources (vacuous)")

    problems = []
    examined = 0
    checked_epoch_inputs = 0
    for leg in legs:
        mod = leg.get("module")
        mas_text = _module_mas_text(mod)
        if mas_text is None:
            problems.append(f"{mod}: cannot open MAS.md to verify epoch source")
            continue
        # Collect the event_epoch output port name(s): single `ports` or split.
        epoch_outs = []
        if isinstance(leg.get("ports"), dict) and leg["ports"].get("event_epoch"):
            epoch_outs.append(leg["ports"]["event_epoch"])
        for side_key in ("ports_gpgpu", "ports_mem", "ports_hipi"):
            side = leg.get(side_key)
            if isinstance(side, dict) and side.get("event_epoch"):
                epoch_outs.append(side["event_epoch"])
        if not epoch_outs:
            problems.append(f"{mod}: producer_leg declares no event_epoch port")
            continue
        examined += 1
        # Each event_epoch output must be a real active OUT row.
        for ep in epoch_outs:
            if not _active_port_row(mas_text, ep, "out"):
                problems.append(f"{mod}: event_epoch output {ep} is not an active out port row")
        # The stamp SOURCE must be a real active input row `current_epoch*_i`, OR — for
        # the epoch OWNER (M02) — its own `current_epoch_o`/`current_epoch_q` (owner
        # self-stamps; it has no input because it IS the source). Any producer with an
        # event_epoch output but NO resolvable current_epoch source = F-03 defect.
        cur_inputs = sorted(set(re.findall(r"current_epoch[a-z0-9_]*_i", mas_text)))
        real_cur = [ci for ci in cur_inputs if _active_port_row(mas_text, ci, "in")]
        owner_self_source = _active_port_row(mas_text, "current_epoch_o", "out") or bool(
            re.search(r"\bcurrent_epoch_q\b", mas_text)
        )
        if real_cur:
            checked_epoch_inputs += 1
        elif owner_self_source and mod == "M02":
            checked_epoch_inputs += 1  # M02 is the epoch owner: self-stamps current_epoch_o/_q
        else:
            problems.append(f"{mod}: has event_epoch output(s) {epoch_outs} but NO active current_epoch*_i input nor owner self-source (F-03 defect)")
        # M11-specific F-01: must stamp system current_epoch_hipi_i, NOT link_epoch.
        if mod == "M11":
            if not _active_port_row(mas_text, "current_epoch_hipi_i", "in"):
                problems.append("M11: missing active current_epoch_hipi_i input (F-01 system-epoch source)")
            # The event_epoch output ROW must not name link_epoch as its basis.
            for line in mas_text.splitlines():
                s = line.lstrip()
                if s.startswith("|") and "m11_first_fault_event_epoch_o" in line:
                    low = line.lower()
                    if "link_epoch" in low and "not" not in low and "no longer" not in low:
                        problems.append("M11: event_epoch row still references link_epoch as basis (F-01)")

    if examined == 0:
        return c.fail("examined 0 producer event_epoch bundles — vacuous")
    ev = {"producers_examined": examined, "with_current_epoch_input": checked_epoch_inputs, "producer_count": len(legs)}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"all {examined} producer event_epoch bundles stamp a real current_epoch*_i system source; "
        f"M11 uses current_epoch_hipi_i (not link_epoch)",
        **ev,
    )


# --------------------------------------------------------------------------
# C16 — M02 is the SOLE system-epoch owner + its §7 fan-out is accurate
#   (C3I F-03/F-06). This checks the FUNCTIONAL epoch bus (the C-08/C-09
#   current_epoch broadcast), which is a SEPARATE model from the per-producer
#   first-fault event_epoch stamping (that is covered by C15 + fill_ownership).
#   Asserts:
#     (a) M02 is the single epoch owner: fill_ownership.event_epoch.owner is
#         per_producer (each stamps its own), and reset_cause owner is M02 — no
#         OTHER module claims to own/broadcast current_epoch. M02 MAS.md declares
#         current_epoch_o as its own output.
#     (b) M02 §7 distribution table names a NON-EMPTY consumer set (M## tokens in
#         the "Distribution table" region).
#     (c) EVERY module M02 lists as a functional epoch consumer actually has an
#         active current_epoch input row (current_epoch*_i / *_epoch_i) — a named
#         §7 consumer with no real epoch input port is a fan-out lie. (One
#         direction: no dangling §7 promise. The reverse — a first-fault stamper
#         that reads current_epoch — is intentionally NOT required to appear in the
#         functional §7 table, since C15 already proves its stamp source.)
#   Examined-0 / empty consumer set = vacuous = FAIL.
# --------------------------------------------------------------------------
def check_m02_epoch_fanout() -> Check:
    c = Check("C16", "M02 sole epoch owner + §7 functional fan-out accurate (every named consumer has a real epoch input, F-03/F-06)")
    m02_text = _module_mas_text("M02")
    if m02_text is None:
        return c.err("cannot open M02 MAS.md")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    problems = []
    # (a) M02 sole ownership.
    fill = (ff or {}).get("fill_ownership") or {}
    ev_owner = (fill.get("event_epoch") or {}).get("owner")
    if ev_owner != "per_producer":
        problems.append(f"fill_ownership.event_epoch.owner={ev_owner}, expected per_producer")
    if (fill.get("reset_cause") or {}).get("owner") != "M02":
        problems.append("fill_ownership.reset_cause.owner != M02 (epoch/reset owner)")
    if not _active_port_row(m02_text, "current_epoch_o", "out"):
        problems.append("M02 has no active current_epoch_o output (the single epoch source)")

    # (b) parse the §7 Distribution table consumer set.
    declared = set()
    in_dist = False
    for line in m02_text.splitlines():
        low = line.lower()
        if "distribution table" in low or ("fan-out" in low and "m02" in low):
            in_dist = True
            continue
        if in_dist:
            # table ends at a blank line following the table, or a new heading.
            if line.startswith("#") or low.startswith("the 2ff sync"):
                in_dist = False
                continue
            if line.lstrip().startswith("|"):
                # consumer module token in the first cell
                first_cell = line.lstrip()[1:].split("|", 1)[0]
                for tok in re.findall(r"\bM\d{2}\b", first_cell):
                    if tok != "M02":
                        declared.add(tok)

    if not declared:
        return c.fail("M02 §7 Distribution table names no consumer modules — vacuous", m02_declared_fanout=[])

    # (c) every declared consumer has a real active epoch input row.
    bad = []
    for mid in sorted(declared):
        base = sorted((DESIGN_ROOT / "mas").glob(f"{mid}_*"))
        if not base:
            bad.append(f"{mid} (no module dir)")
            continue
        mp = base[0] / "MAS.md"
        if not mp.exists():
            bad.append(f"{mid} (no MAS.md)")
            continue
        text = mp.read_text()
        epoch_in_ports = sorted(set(re.findall(r"[a-z0-9_]*epoch[a-z0-9_]*_i\b", text)))
        has_real = any(_active_port_row(text, p, "in") for p in epoch_in_ports)
        if not has_real:
            bad.append(f"{mid} (no active *epoch*_i input)")
    for b in bad:
        problems.append(f"M02 §7 names consumer {b} with no real epoch input port")

    ev = {"m02_declared_fanout": sorted(declared), "consumers_verified": len(declared) - len(bad)}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"M02 is sole epoch owner; §7 fan-out lists {len(declared)} consumers, all with a real epoch input port",
        **ev,
    )


# --------------------------------------------------------------------------
# C17 — clock-domain / CDC-primitive / DataWidth / same-domain consistency
#   (C3I F-02/F-09). For every producer_leg: its clock_domain must equal its
#   aggregator leg's clock_domain; a cross-domain leg must name a
#   cbb_req_ack_sync DataWidth=168 SyncStages=2 instance in
#   aggregator_cdc_instances; a same-domain leg (LEG_SEC/LEG_CTRL, clk_sys) must be
#   cdc_primitive=none_same_domain. M13 specifically MUST be clk_sys +
#   none_same_domain + LEG_CTRL (NOT u_ff_cdc_hipi) — the C3I F-02 relocation.
#   Dual-domain M09/M12 checked per side. Examined-0 = vacuous = FAIL.
# --------------------------------------------------------------------------
def check_leg_clock_cdc_consistency() -> Check:
    c = Check("C17", "producer clock_domain==leg domain; cross-domain->168b cbb_req_ack_sync; M13 clk_sys same-domain LEG_CTRL (F-02)")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    agg_legs = (ff or {}).get("aggregator_legs") or {}
    cdc_insts = (ff or {}).get("aggregator_cdc_instances") or {}
    legs = (ff or {}).get("producer_legs") or []
    if not agg_legs or not legs:
        return c.fail("aggregator_legs or producer_legs missing — vacuous")

    problems = []
    examined = 0
    m13_seen = False
    for leg in legs:
        mod = leg.get("module")
        agg = leg.get("aggregator_leg")
        cdc = leg.get("cdc_primitive")
        dom = leg.get("clock_domain")
        # Normalize dual-domain (lists) into per-side tuples.
        aggs = agg if isinstance(agg, list) else [agg]
        cdcs = cdc if isinstance(cdc, list) else [cdc]
        doms = dom if isinstance(dom, list) else [dom]
        for i, aleg in enumerate(aggs):
            examined += 1
            leg_dom = (agg_legs.get(aleg) or {}).get("clock_domain")
            this_cdc = cdcs[i] if i < len(cdcs) else cdcs[-1]
            this_dom = doms[i] if i < len(doms) else doms[-1]
            # clock-domain agreement (allow the LEG_CLK ref_clk_i_and_clk_sys compound).
            if leg_dom and this_dom and this_dom not in leg_dom and leg_dom not in this_dom:
                problems.append(f"{mod}->{aleg}: producer domain {this_dom} != leg domain {leg_dom}")
            same_domain = (this_cdc == "none_same_domain")
            if same_domain:
                # same-domain leg must be a clk_sys leg (LEG_SEC/LEG_CTRL).
                if aleg not in ("LEG_SEC", "LEG_CTRL"):
                    problems.append(f"{mod}->{aleg}: none_same_domain but leg is not a clk_sys same-domain leg")
            else:
                # cross-domain: must name a real 168b/2-stage cbb_req_ack_sync instance.
                inst = cdc_insts.get(this_cdc)
                if not isinstance(inst, dict):
                    problems.append(f"{mod}->{aleg}: cdc_primitive {this_cdc} not in aggregator_cdc_instances")
                else:
                    if inst.get("cbb") != "cbb_req_ack_sync":
                        problems.append(f"{mod}->{aleg}: {this_cdc} cbb!=cbb_req_ack_sync ({inst.get('cbb')})")
                    if int(inst.get("data_width", 0)) != EXPECT_ENVELOPE_WIDTH:
                        problems.append(f"{mod}->{aleg}: {this_cdc} data_width={inst.get('data_width')} != 168")
                    if int(inst.get("sync_stages", 0)) != 2:
                        problems.append(f"{mod}->{aleg}: {this_cdc} sync_stages={inst.get('sync_stages')} != 2")
            # M13-specific F-02 relocation assertions.
            if mod == "M13":
                m13_seen = True
                if aleg != "LEG_CTRL":
                    problems.append(f"M13 aggregator_leg={aleg}, expected LEG_CTRL (F-02)")
                if this_cdc != "none_same_domain":
                    problems.append(f"M13 cdc_primitive={this_cdc}, expected none_same_domain (F-02: clk_sys-native, NOT u_ff_cdc_hipi)")
                if this_dom != "clk_sys":
                    problems.append(f"M13 clock_domain={this_dom}, expected clk_sys (F-02)")
    if not m13_seen:
        problems.append("M13 producer_leg not found — cannot verify F-02 relocation")
    if examined == 0:
        return c.fail("examined 0 leg/side pairs — vacuous")
    ev = {"leg_sides_examined": examined, "cdc_instances": sorted(cdc_insts.keys())}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"{examined} leg/side pairs clock-consistent; cross-domain legs all 168b/2-stage; "
        f"M13 is clk_sys same-domain LEG_CTRL",
        **ev,
    )


# --------------------------------------------------------------------------
# C18 — fill_ownership source_port resolves + per-leg member_order complete &
#   non-duplicated (C3I F-05/F-10).
#   (a) fill_ownership.reset_cause / launch_sequence: owner module must exist AND
#       the named source_port must be a real active OUT row in that owner's MAS.md
#       (m02_reset_cause_o in M02, m08_launch_sequence_snapshot_o in M08).
#   (b) aggregator.arbitration.member_order must exist and, for EVERY leg in
#       aggregator_legs, declare a member order that COVERS exactly that leg's
#       members (dual-side named M09_mem/M09_gpgpu/M12_mem/M12_hipi) with NO
#       missing member, NO extra member, and NO duplicate rank.
# --------------------------------------------------------------------------
def check_fill_and_member_order() -> Check:
    c = Check("C18", "fill_ownership source_port resolves to real port; per-leg member_order complete & non-duplicated (F-05/F-10)")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    problems = []

    # (a) fill_ownership source ports resolve to real OUT rows in the owner module.
    fill = (ff or {}).get("fill_ownership") or {}
    fill_checked = 0
    for fld in ("reset_cause", "launch_sequence"):
        spec = fill.get(fld) or {}
        owner = spec.get("owner")
        src = spec.get("source_port")
        if not owner:
            problems.append(f"fill_ownership.{fld}: no owner")
            continue
        if not src:
            problems.append(f"fill_ownership.{fld}: no source_port (F-10 requires a named port)")
            continue
        mas_text = _module_mas_text(owner)
        if mas_text is None:
            problems.append(f"fill_ownership.{fld}: owner {owner} has no resolvable MAS.md")
            continue
        if not _active_port_row(mas_text, src, "out"):
            problems.append(f"fill_ownership.{fld}: source_port {src} is not an active out row in {owner}")
        else:
            fill_checked += 1

    # (b) member_order completeness vs aggregator_legs membership.
    arb = ((ff or {}).get("aggregator") or {}).get("arbitration") or {}
    member_order = arb.get("member_order")
    agg_legs = (ff or {}).get("aggregator_legs") or {}
    legs_checked = 0
    if not isinstance(member_order, dict):
        problems.append("aggregator.arbitration.member_order block missing (F-05)")
    else:
        # Map dual-side member tokens to their base module for membership comparison.
        def _base(tok: str) -> str:
            return tok.split("_", 1)[0] if "_" in tok else tok
        for lid, meta in agg_legs.items():
            members = set((meta or {}).get("members") or [])
            order = member_order.get(lid)
            if order is None:
                problems.append(f"member_order missing leg {lid}")
                continue
            if not isinstance(order, list) or not order:
                problems.append(f"member_order[{lid}] is not a non-empty list")
                continue
            # duplicate rank check
            if len(order) != len(set(order)):
                problems.append(f"member_order[{lid}] has duplicate entries: {order}")
            # membership: the BASE modules of the order must equal the leg members.
            order_bases = {_base(x) for x in order}
            missing = members - order_bases
            extra = order_bases - members
            if missing:
                problems.append(f"member_order[{lid}] missing members {sorted(missing)}")
            if extra:
                problems.append(f"member_order[{lid}] has non-member entries {sorted(extra)}")
            legs_checked += 1
        if legs_checked == 0:
            problems.append("member_order present but 0 legs cross-checked — vacuous")

    ev = {"fill_fields_checked": fill_checked, "legs_member_order_checked": legs_checked}
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"fill_ownership reset_cause+launch_sequence source ports resolve; "
        f"member_order complete & non-duplicated for {legs_checked} legs",
        **ev,
    )


# --------------------------------------------------------------------------
# C3K G3 (Worker C) shared helpers for C19..C23
# --------------------------------------------------------------------------
def _md_section_lines(text: str, start_re: str, end_res) -> list:
    """Return the lines strictly BETWEEN a heading matching start_re and the
    first subsequent line matching any of end_res (exclusive both ends)."""
    out = []
    on = False
    for line in text.splitlines():
        if not on:
            if re.match(start_re, line):
                on = True
            continue
        if any(re.match(e, line) for e in end_res):
            break
        out.append(line)
    return out


def _md_table_rows(lines: list) -> list:
    """Split Markdown pipe-table lines into cell lists (leading/trailing empties
    dropped), skipping the header separator (---) rows. Header row is kept — the
    caller decides. Each returned entry is the list of stripped cell strings."""
    rows = []
    for line in lines:
        if not line.lstrip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        # separator row like |---|---|
        if cells and all(re.fullmatch(r":?-{2,}:?", c) or c == "" for c in cells):
            continue
        rows.append(cells)
    return rows


def _hex_in(cell: str):
    """Return the int value of a `0xNN`-style token in a cell, or None. Uses the
    FIRST 2-digit hex token (ignores en-dash ranges' second endpoint)."""
    m = re.search(r"0x[0-9A-Fa-f]+", cell.replace("`", ""))
    return int(m.group(0), 16) if m else None


# --------------------------------------------------------------------------
# C19 — M01 §8 producer sink rows (the mirror of C9 on the AGGREGATOR SINK side).
#   Open M01 MAS §8, parse the "Producer bundle | Leg | Source clock | Ack-back |
#   CDC" table. Cross-check the physical bundle set against first_fault_event.yaml
#   (14 producers + M09 dual-side + M12 dual-side = 16 physical bundles). Assert
#   EACH physical bundle has a matching sink row that (a) names the producer module,
#   (b) names a distinct ack-back port, and that (c) no two bundles share an ack.
#   Deleting any §8 sink row, or collapsing the table, MUST fail. Anti-vacuity:
#   HARD FAIL if <16 rows parse or the §8 table can't be located.
# --------------------------------------------------------------------------
def check_m01_producer_sinks() -> Check:
    c = Check("C19", "M01 §8 producer sink rows: 16 physical bundles, each a distinct-ack active sink (F-04 sink-side)")
    if not M01_MAS.exists():
        return c.err(f"missing {M01_MAS}")
    if not FIRST_FAULT_YAML.exists():
        return c.err(f"missing {FIRST_FAULT_YAML}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    # Build the EXPECTED physical-bundle set from producer_legs: one bundle per
    # `ports`, plus one per ports_<side> for dual_domain_split legs.
    legs = (ff or {}).get("producer_legs") or []
    expected = set()  # (module, side)  side in {"", "gpgpu", "mem", "hipi"}
    for leg in legs:
        mod = leg.get("module")
        if isinstance(leg.get("ports"), dict):
            expected.add((mod, ""))
        for skey, side in (("ports_gpgpu", "gpgpu"), ("ports_mem", "mem"), ("ports_hipi", "hipi")):
            if isinstance(leg.get(skey), dict):
                expected.add((mod, side))
    if not expected:
        return c.fail("no producer bundles derivable from first_fault_event.yaml (vacuous expected set)")

    # Parse the M01 §8 sink table.
    sec = _md_section_lines(M01_MAS.read_text(), r"^##\s*8\.", [r"^##\s*9\."])
    rows = _md_table_rows(sec)
    problems = []
    parsed = []  # (module, side, ack_port)
    acks_seen = {}  # ack_port -> row index
    sink_conns = {}  # (module, side) -> ack_port
    for cells in rows:
        c1 = cells[0] if cells else ""
        if "Producer bundle" in c1 or "producer bundle" in c1.lower():
            continue  # header
        joined = " ".join(cells)
        mmod = re.search(r"M\d{2}", c1)
        if not mmod:
            continue
        mod = mmod.group(0)
        mack = re.search(r"m\d{2}_first_fault_ack[a-z0-9_]*_i", joined)
        ack = mack.group(0) if mack else None
        # side from the ack suffix (or bundle-name suffix)
        side = ""
        probe = ack or joined
        if re.search(r"_gpgpu_(?:o|i)\b", probe) or "_gpgpu_o" in c1:
            side = "gpgpu"
        elif re.search(r"_mem_(?:o|i)\b", probe) or "_mem_o" in c1:
            side = "mem"
        elif re.search(r"_hipi_(?:o|i)\b", probe) or "_hipi_o" in c1:
            side = "hipi"
        parsed.append((mod, side, ack))
        if not ack:
            problems.append(f"§8 row for {mod}{('/' + side) if side else ''} has no ack-back port")
            continue
        if ack in acks_seen:
            problems.append(f"§8 ack port '{ack}' shared by two sink rows ({acks_seen[ack]} and {mod}{('/' + side) if side else ''})")
        acks_seen[ack] = f"{mod}{('/' + side) if side else ''}"
        sink_conns[(mod, side)] = ack

    # Anti-vacuity: the §8 table must have produced >=16 data rows.
    if len(parsed) < 16:
        return c.fail(
            f"M01 §8 sink table parsed only {len(parsed)} bundle rows (<16) — table missing/deleted/unparsable (vacuous)",
            parsed_rows=len(parsed),
            expected_bundles=len(expected),
        )

    # Every EXPECTED bundle must have a matching sink row.
    got = set(sink_conns.keys())
    missing = sorted(f"{m}{('/' + s) if s else ''}" for (m, s) in (expected - got))
    for miss in missing:
        problems.append(f"expected producer bundle '{miss}' has NO active §8 sink row in M01")
    extra = sorted(f"{m}{('/' + s) if s else ''}" for (m, s) in (got - expected))
    for ex in extra:
        problems.append(f"M01 §8 has a sink row '{ex}' with no matching producer bundle")

    ev = {
        "expected_bundle_count": len(expected),
        "parsed_sink_rows": len(parsed),
        "distinct_acks": len(acks_seen),
        "missing_sinks": missing,
        "extra_sinks": extra,
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"all {len(expected)} physical producer bundles have a distinct-ack active §8 sink row in M01 "
        f"({len(acks_seen)} unique acks, 0 shared)",
        **ev,
    )


# --------------------------------------------------------------------------
# C20 — envelope field-by-field across 3-4 authorities (NOT sum-only).
#   Cross-checks EACH payload field's [hi:lo]+width against:
#     (1) M01 §7 envelope layout (168-bit)
#     (2) M05 §11.3/§11.3.1 payload bit-map (152-bit)
#     (3) first_fault_event.yaml csr_record.fields[].payload_bits + width
#     (4) the RDL FIRST_FAULT_* register widths
#   FAIL if ANY single field disagrees across authorities, if §7 total != 168, or
#   if §11.3 total != 152. A same-sum field swap (e.g. fault_code<->requester_id,
#   both 8-bit) is caught because the field NAMES bind to their slices. Anti-vacuity:
#   HARD FAIL if <6 payload fields parse from any authority.
# --------------------------------------------------------------------------
def check_envelope_field_cross_authority() -> Check:
    c = Check("C20", "envelope field-by-field across M01 §7 / M05 §11.3 / first_fault_event.yaml / RDL (not sum-only)")
    for f in (M01_MAS, M05_MAS, FIRST_FAULT_YAML, RDL_FILE):
        if not f.exists():
            return c.err(f"missing {f}")
    try:
        import yaml

        ff = yaml.safe_load(FIRST_FAULT_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {FIRST_FAULT_YAML.name}: {e}")

    problems = []

    # (1) M01 §7 envelope layout — parse name[hi:lo] tokens; assert total 168.
    sec7 = _md_section_lines(M01_MAS.read_text(), r"^##\s*7\.", [r"^##\s*8\."])
    m01_layout = {}
    for name, hi, lo in re.findall(r"([a-zA-Z_]\w*)\s*\[\s*(\d+)\s*:\s*(\d+)\s*\]", "\n".join(sec7)):
        if name in EXPECT_ENVELOPE_FIELDS and name not in m01_layout:
            m01_layout[name] = (int(hi), int(lo))
    if "=" in "\n".join(sec7):
        m168 = re.search(r"=\s*\*\*\s*168\s*\*\*|=\s*\*\*168\*\*|=\s*168\b|\*\*168\*\*", "\n".join(sec7))
        if not m168:
            problems.append("M01 §7 envelope arithmetic does not total 168")
    if len(m01_layout) < len(EXPECT_ENVELOPE_FIELDS):
        problems.append(f"M01 §7 layout parsed {len(m01_layout)}/{len(EXPECT_ENVELOPE_FIELDS)} envelope fields")

    # (2) M05 §11.3.1 payload bit-map table — payload bits + width per CSR field.
    sec11 = _md_section_lines(
        M05_MAS.read_text(), r"^###\s*11\.3\.1", [r"^###\s*11\.3\.2", r"^##\s*12"]
    )
    m05_slices = {}  # csr-field-name -> (hi, lo, width)
    m05_field_map = {  # payload-field -> the CSR label token to look for in M05
        "launch_sequence": "FIRST_FAULT_SEQ",
        "fault_code": "FIRST_FAULT_CODE",
        "requester_id": "FIRST_FAULT_REQID",
        "address": "FIRST_FAULT_ADDR",
        "syndrome": "FIRST_FAULT_SYNDROME",
        "reset_cause": "FIRST_FAULT_RESET_CAUSE",
    }
    for cells in _md_table_rows(sec11):
        joined = " ".join(cells)
        mbits = re.search(r"\[\s*(\d+)\s*:\s*(\d+)\s*\]", cells[0] if cells else "")
        if not mbits:
            continue
        hi, lo = int(mbits.group(1)), int(mbits.group(2))
        for pf, label in m05_field_map.items():
            if label in joined:
                # address spans two rows in RDL but ONE payload row in M05 (64-bit).
                if pf in m05_slices:
                    ph, pl, _ = m05_slices[pf]
                    m05_slices[pf] = (max(ph, hi), min(pl, lo), max(ph, hi) - min(pl, lo) + 1)
                else:
                    m05_slices[pf] = (hi, lo, hi - lo + 1)
                break
    # M05 §11.3 declares the 152 total ("Sum = ... = **152**").
    if not re.search(r"=\s*\*\*152\*\*|\*\*152\*\*", "\n".join(
        _md_section_lines(M05_MAS.read_text(), r"^##\s*11\.3\b|^###\s*11\.3\.1", [r"^###\s*11\.3\.2", r"^##\s*12"])
    )):
        # fall back: search the whole §11.3 region
        reg = _md_section_lines(M05_MAS.read_text(), r"^##\s*11\.3\b", [r"^##\s*12"])
        if not re.search(r"\b152\b", "\n".join(reg)):
            problems.append("M05 §11.3 payload total 152 not found")

    # (3) first_fault_event.yaml csr_record.fields[].payload_bits + width.
    rec = (ff or {}).get("csr_record") or {}
    yaml_fields = rec.get("fields") or {}
    yaml_slices = {}
    for fname, fdef in yaml_fields.items():
        pb = (fdef or {}).get("payload_bits")
        w = (fdef or {}).get("width")
        if isinstance(pb, str):
            mb = re.match(r"\s*(\d+)\s*:\s*(\d+)\s*", pb)
            if mb:
                yaml_slices[fname] = (int(mb.group(1)), int(mb.group(2)), int(w) if w else None)
    if (rec.get("payload_width_bits") != EXPECT_PAYLOAD_SUM
            or rec.get("envelope_width_bits") != EXPECT_ENVELOPE_WIDTH):
        problems.append(
            f"first_fault_event.yaml payload_width_bits={rec.get('payload_width_bits')} / "
            f"envelope_width_bits={rec.get('envelope_width_bits')} (expected {EXPECT_PAYLOAD_SUM}/{EXPECT_ENVELOPE_WIDTH})"
        )

    # (4) RDL FIRST_FAULT_* register widths (data[hi:lo]).
    rdl_widths = {}  # register instance name -> width
    try:
        from systemrdl import RDLCompiler
        from systemrdl.node import FieldNode

        rdlc = RDLCompiler()
        rdlc.compile_file(str(RDL_FILE))
        root = rdlc.elaborate()

        def _walk(node):
            for ch in node.children():
                if isinstance(ch, FieldNode):
                    reg = ch.parent.inst_name.upper()
                    if reg.startswith("FIRST_FAULT_"):
                        rdl_widths[reg] = ch.width
                _walk(ch)

        _walk(root.top)
    except ImportError as e:
        return c.err(f"systemrdl-compiler not importable: {e}")
    except Exception as e:  # noqa: BLE001
        return c.err(f"RDL walk failed: {str(e).splitlines()[0]}")
    if len(rdl_widths) == 0:
        problems.append("RDL walk found 0 FIRST_FAULT_* registers (vacuous)")

    # Anti-vacuity: each of the 6 payload fields must have parsed from M01 §7 and YAML.
    if len(m01_layout) == 0 or len(yaml_slices) == 0 or len(m05_slices) == 0:
        return c.fail(
            "one or more authorities yielded 0 parsed payload fields — vacuous",
            m01_fields=len(m01_layout), m05_fields=len(m05_slices), yaml_fields=len(yaml_slices),
        )

    # Field-by-field reconciliation (the teeth).
    for pf, (ehi, elo, ew) in EXPECT_PAYLOAD_FIELDS.items():
        # (1) M01 §7 — the envelope uses envelope-space [167:0].
        if pf in m01_layout:
            ghi, glo = m01_layout[pf]
            if (ghi, glo) != (ehi, elo):
                problems.append(f"M01 §7 '{pf}' at [{ghi}:{glo}] (expected [{ehi}:{elo}])")
        else:
            problems.append(f"M01 §7 layout missing '{pf}'")
        # (3) YAML payload_bits use the SAME absolute [151:0] numbering as the
        # envelope (event_epoch sits ABOVE at [167:152]; the 6 payload fields keep
        # their envelope positions), so no offset shift.
        if pf in yaml_slices:
            yhi, ylo, yw = yaml_slices[pf]
            if (yhi, ylo) != (ehi, elo):
                problems.append(f"first_fault_event.yaml '{pf}' payload_bits [{yhi}:{ylo}] (expected [{ehi}:{elo}])")
            if yw is not None and yw != ew:
                problems.append(f"first_fault_event.yaml '{pf}' width {yw} (expected {ew})")
        else:
            problems.append(f"first_fault_event.yaml payload fields missing '{pf}'")
        # (2) M05 §11.3.1 slices are likewise absolute payload/envelope positions.
        if pf in m05_slices:
            mhi, mlo, mw = m05_slices[pf]
            if (mhi, mlo) != (ehi, elo):
                problems.append(f"M05 §11.3.1 '{pf}' at [{mhi}:{mlo}] (expected [{ehi}:{elo}])")
        else:
            problems.append(f"M05 §11.3.1 payload map missing '{pf}'")
        # (4) RDL register width(s) sum to the field width.
        regs, rw = EXPECT_RDL_FIELD_REGS.get(pf, ([], ew))
        got_w = sum(rdl_widths.get(r.upper(), 0) for r in regs)
        if rdl_widths and got_w != rw:
            problems.append(f"RDL {regs} width sum {got_w} (expected {rw}) for '{pf}'")

    ev = {
        "m01_layout": {k: list(v) for k, v in sorted(m01_layout.items())},
        "m05_payload_slices": {k: list(v) for k, v in sorted(m05_slices.items())},
        "yaml_payload_slices": {k: list(v) for k, v in sorted(yaml_slices.items())},
        "rdl_first_fault_widths": dict(sorted(rdl_widths.items())),
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        "all 6 payload fields agree field-by-field across M01 §7 (168) / M05 §11.3 (152) / "
        "first_fault_event.yaml / RDL widths; no same-sum swap possible",
        **ev,
    )


# --------------------------------------------------------------------------
# C21 — M05 §12/§13 derived set-equality vs the machine authorities.
#   Open M05 §12.1 (live) + §12.2 (withdrawn) + §13. Cross-check bidirectionally
#   against error_code.yaml fault_code_partition (live/withdrawn) + fault_code_
#   numeric_map, and §13 against requester_id_map.yaml non_transaction_log_only_reqid
#   + transaction AXI ID pools. FAIL if the sets diverge in EITHER direction, if
#   0x34 leaks into M05 §12.1 live, or if any live code is missing from M05.
#   Anti-vacuity: HARD FAIL if 0 code rows parse from M05 §12.1.
# --------------------------------------------------------------------------
def check_m05_derived_view() -> Check:
    c = Check("C21", "M05 §12/§13 == error_code.yaml / requester_id_map.yaml (bidirectional set-equality, derived view)")
    for f in (M05_MAS, ERROR_CODE_YAML, REQUESTER_ID_YAML):
        if not f.exists():
            return c.err(f"missing {f}")
    try:
        import yaml

        ec = _load_error_code()
        rid = yaml.safe_load(REQUESTER_ID_YAML.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load authority YAML: {e}")

    problems = []
    text = M05_MAS.read_text()

    # --- fault_code sets ---
    # error_code.yaml authority: fault_code_partition.live / .withdrawn.
    part = ec.get("fault_code_partition") or {}
    auth_live = {_norm_code(x) for x in (part.get("live") or [])}
    auth_withdrawn = {_norm_code(x) for x in (part.get("withdrawn") or [])}
    # sanity: partition.live must equal numeric_map minus 0x00 minus withdrawn.
    numeric_map = ec.get("fault_code_numeric_map") or {}
    nm_capturable = {
        _norm_code(k) for k in numeric_map
        if _norm_code(k) != 0x00 and _norm_code(k) not in auth_withdrawn
    }
    if auth_live != nm_capturable:
        problems.append(
            f"error_code.yaml INTERNAL: fault_code_partition.live != numeric_map-capturable "
            f"(only_partition={sorted(hex(x) for x in auth_live - nm_capturable)}, "
            f"only_map={sorted(hex(x) for x in nm_capturable - auth_live)})"
        )

    # M05 §12.1 live decode (exclude 0x00 reserved) + §12.2 withdrawn.
    live_lines = _md_section_lines(text, r"^###\s*12\.1", [r"^###\s*12\.2", r"^##\s*13"])
    wd_lines = _md_section_lines(text, r"^###\s*12\.2", [r"^##\s*13"])
    m05_live = set()
    for cells in _md_table_rows(live_lines):
        v = _hex_in(cells[0]) if cells else None
        if v is not None and v != 0x00:
            m05_live.add(v)
    m05_withdrawn = set()
    for cells in _md_table_rows(wd_lines):
        v = _hex_in(cells[0]) if cells else None
        if v is not None:
            m05_withdrawn.add(v)

    if not m05_live:
        return c.fail("M05 §12.1 parsed 0 live fault-code rows — vacuous", m05_live=[], m05_withdrawn=[])

    # Bidirectional set equality (live).
    only_m05 = sorted(m05_live - auth_live)
    only_auth = sorted(auth_live - m05_live)
    for x in only_m05:
        problems.append(f"§12.1 live 0x{x:02X} not in error_code.yaml live partition")
    for x in only_auth:
        problems.append(f"error_code.yaml live 0x{x:02X} missing from M05 §12.1")
    # Withdrawn 0x34 must be in §12.2 and NOT in §12.1 live.
    for x in sorted(auth_withdrawn):
        if x in m05_live:
            problems.append(f"withdrawn 0x{x:02X} leaked into M05 §12.1 live decode")
        if x not in m05_withdrawn:
            problems.append(f"withdrawn 0x{x:02X} missing from M05 §12.2")
    if m05_withdrawn != auth_withdrawn:
        problems.append(
            f"§12.2 withdrawn set {sorted(hex(x) for x in m05_withdrawn)} != "
            f"authority {sorted(hex(x) for x in auth_withdrawn)}"
        )

    # --- requester_id §13 vs requester_id_map.yaml ---
    s13 = _md_section_lines(text, r"^##\s*13", [r"^##\s*14", r"^##\s*15"])
    m05_reqids = set()  # single-value log-only tokens (0xF0-0xFB)
    m05_ranges = []     # range tokens like 0x00-0x0F
    for cells in _md_table_rows(s13):
        c1 = cells[0].replace("`", "") if cells else ""
        hexes = re.findall(r"0x[0-9A-Fa-f]+", c1)
        if len(hexes) == 1:
            m05_reqids.add(int(hexes[0], 16))
        elif len(hexes) >= 2:
            m05_ranges.append((int(hexes[0], 16), int(hexes[1], 16)))
    # authority non-transaction reqids.
    auth_reqids = {_norm_code(k) for k in (rid.get("non_transaction_log_only_reqid") or {})}
    # M05 §13 single tokens should equal the allocated non-txn reqids (0xF0-0xFB);
    # the 0xFC-0xFF "reserved" appears only as a range row, so compare the singles.
    only_m05_r = sorted(m05_reqids - auth_reqids)
    only_auth_r = sorted(auth_reqids - m05_reqids)
    for x in only_m05_r:
        problems.append(f"§13 reqid 0x{x:02X} not in requester_id_map.yaml non_transaction_log_only_reqid")
    for x in only_auth_r:
        problems.append(f"requester_id_map.yaml non-txn reqid 0x{x:02X} missing from M05 §13")
    # transaction AXI ID pools must be represented as range rows (0x00-0x0F, 0x10-0x17).
    pools = []
    for req in (rid.get("requesters") or []):
        pool = req.get("downstream_axi_id_pool")
        if isinstance(pool, list):
            vals = [_norm_code(v) for v in pool if isinstance(v, str) and v.lower().startswith("0x")]
            if vals:
                pools.append((min(vals), max(vals)))
    for lo, hi in pools:
        if not any(rlo <= lo and rhi >= hi for (rlo, rhi) in m05_ranges):
            problems.append(f"§13 missing transaction AXI ID range covering 0x{lo:02X}-0x{hi:02X}")

    ev = {
        "m05_live_count": len(m05_live),
        "authority_live_count": len(auth_live),
        "m05_withdrawn": sorted(f"0x{x:02X}" for x in m05_withdrawn),
        "m05_reqids": sorted(f"0x{x:02X}" for x in m05_reqids),
        "authority_reqids": sorted(f"0x{x:02X}" for x in auth_reqids),
        "only_m05_codes": [f"0x{x:02X}" for x in only_m05],
        "only_auth_codes": [f"0x{x:02X}" for x in only_auth],
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"M05 §12.1 live ({len(m05_live)}) == error_code.yaml live; 0x34 withdrawn-only; "
        f"§13 reqids ({len(m05_reqids)}) == requester_id_map.yaml non-txn set; txn ID ranges present",
        **ev,
    )


# --------------------------------------------------------------------------
# C22 — current_epoch driver graph (forward + reverse).
#   Sweep ALL mas/M*/MAS.md for active `current_epoch*_i` input rows; parse each
#   row's SOURCE cell. FORWARD: every module named in M02 §7 distribution table
#   has a real current_epoch*_i input. REVERSE: every current_epoch*_i input
#   across all modules attributes to M02 (the sole current_epoch_o owner); FAIL if
#   any epoch input's source cell names M05 / M99 / a module with no current_epoch_o
#   output. Also FAIL if M02 §7 omits a real consumer (reverse-incompleteness).
#   Anti-vacuity: HARD FAIL if 0 epoch inputs found or 0 M02 §7 rows.
# --------------------------------------------------------------------------
def check_epoch_driver_graph() -> Check:
    c = Check("C22", "current_epoch driver graph: every epoch input attributes to M02; M02 §7 fan-out complete (forward+reverse)")
    m02_text = _module_mas_text("M02")
    if m02_text is None:
        return c.err("cannot open M02 MAS.md")

    problems = []

    # Reverse: sweep every module for active current_epoch*_i input rows + source.
    epoch_input_mods = set()
    epoch_input_rows = 0
    for base in sorted((DESIGN_ROOT / "mas").glob("M*")):
        mp = base / "MAS.md"
        if not mp.exists():
            continue
        mid = base.name.split("_")[0]
        for line in mp.read_text().splitlines():
            s = line.lstrip()
            if not s.startswith("|"):
                continue
            if not re.search(r"current_epoch[a-z0-9_]*_i\b", line):
                continue
            cells = [x.replace("*", "").replace("`", "").strip() for x in line.strip().strip("|").split("|")]
            if len(cells) < 2:
                continue
            direction = cells[1].lower() if len(cells) > 1 else ""
            if direction != "in":
                continue
            epoch_input_rows += 1
            epoch_input_mods.add(mid)
            # Source cell: the port table is | port | dir | width | clk | rst | SOURCE | notes |
            src = cells[5] if len(cells) > 5 else ""
            tok = re.search(r"M\d{2}", src)
            drv = tok.group(0) if tok else None
            if drv is None:
                problems.append(f"{mid}: epoch input '{cells[0][:32]}' has no module in its source cell")
            elif drv != EXPECT_EPOCH_OWNER:
                problems.append(
                    f"{mid}: epoch input '{cells[0][:32]}' attributes to {drv} "
                    f"(expected {EXPECT_EPOCH_OWNER}, the sole current_epoch_o owner)"
                )

    if epoch_input_rows == 0:
        return c.fail("found 0 active current_epoch*_i input rows across all modules — vacuous")

    # M02 must be the sole current_epoch_o owner: assert its output row exists AND
    # no OTHER module declares a current_epoch_o (the system epoch source).
    if not _active_port_row(m02_text, "current_epoch_o", "out"):
        problems.append("M02 has no active current_epoch_o output (the sole system-epoch source)")
    rogue_owners = []
    for base in sorted((DESIGN_ROOT / "mas").glob("M*")):
        mid = base.name.split("_")[0]
        if mid == "M02":
            continue
        mp = base / "MAS.md"
        if not mp.exists():
            continue
        # A rogue system-epoch owner would declare `current_epoch_o` (NOT the
        # per-side re-broadcast current_epoch_gpgpu_o/_mem_o/_hipi_o that CDC
        # bridges legitimately forward). Match the bare system name only.
        for line in mp.read_text().splitlines():
            s = line.lstrip()
            if not s.startswith("|"):
                continue
            if _active_port_row(mp.read_text(), "current_epoch_o", "out"):
                if mid not in rogue_owners:
                    rogue_owners.append(mid)
                break
    for r in rogue_owners:
        problems.append(f"{r} also declares current_epoch_o — M02 must be the SOLE system-epoch owner")

    # Forward: parse M02 §7 distribution consumer set; each must have a real input.
    sec7 = _md_section_lines(m02_text, r"^##\s*7\.", [r"^##\s*8\."])
    declared = set()
    for cells in _md_table_rows(sec7):
        c1 = cells[0] if cells else ""
        if "Consumer" in c1 and "domain" not in c1.lower():
            continue  # header
        for tok in re.findall(r"\bM\d{2}\b", c1):
            if tok != "M02":
                declared.add(tok)
    if not declared:
        return c.fail("M02 §7 distribution table names 0 consumer modules — vacuous")

    # Forward completeness: every declared §7 consumer has a real epoch input.
    for mid in sorted(declared):
        if mid not in epoch_input_mods:
            problems.append(f"M02 §7 names consumer {mid} but it has no active current_epoch*_i input row")
    # Reverse completeness: every real epoch consumer is named in M02 §7.
    for mid in sorted(epoch_input_mods):
        if mid not in declared:
            problems.append(f"module {mid} has a current_epoch*_i input but is NOT listed in M02 §7 fan-out (reverse-incompleteness)")

    ev = {
        "epoch_input_rows": epoch_input_rows,
        "epoch_consumer_modules": sorted(epoch_input_mods),
        "m02_section7_consumers": sorted(declared),
        "rogue_epoch_owners": sorted(rogue_owners),
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"all {epoch_input_rows} current_epoch*_i inputs across {len(epoch_input_mods)} modules attribute to M02; "
        f"M02 §7 fan-out lists exactly those consumers (forward+reverse complete); M02 sole owner",
        **ev,
    )


# --------------------------------------------------------------------------
# C23 — tree-wide counter representability/reachability (generalizes G1).
#   Read arch_spec/SYS/counter_validation_manifest.yaml. For EVERY entry assert
#   the manifest's own invariant per direction:
#     up-counter:   2^width_bits > threshold AND comparator == '>=' AND
#                   saturating_no_wrap AND terminal_reachable
#     down-counter: comparator == '==0' AND 2^width_bits > threshold (load fits)
#                   AND saturating_no_wrap AND terminal_reachable
#   ADDITIONALLY (the teeth, C3M G-C3L-4): for EVERY entry (was M03/M07-only),
#   OPEN the real module files in source_files and confirm the live text carries
#   the manifest width + comparator, and — for up-counters — that no live
#   non-prose line carries the dead `== <threshold>` signature. Expected tokens
#   are DERIVED from each manifest row, so the manifest cannot drift from the
#   modules and a newly-added counter is covered automatically. FAIL on the
#   dead-counter signature (2^width <= threshold with '==' on an up-counter) or a
#   manifest/live mismatch. Anti-vacuity: HARD FAIL if 0 entries or unreadable.
# --------------------------------------------------------------------------
def check_counter_manifest() -> Check:
    c = Check("C23", "tree-wide counter representability + ALL-entry live-vs-manifest cross-verify (dead-counter class; C3M generalizes G1/G-C3L-1/G-C3L-4)")
    if not COUNTER_MANIFEST.exists():
        return c.err(f"missing {COUNTER_MANIFEST}")
    try:
        import yaml

        man = yaml.safe_load(COUNTER_MANIFEST.read_text())
    except Exception as e:  # noqa: BLE001
        return c.err(f"cannot load {COUNTER_MANIFEST.name}: {e}")

    counters = (man or {}).get("counters") or []
    if not counters:
        return c.fail("counter_validation_manifest.yaml has 0 counter entries — vacuous")

    problems = []
    checked = 0
    for entry in counters:
        mod = entry.get("module")
        reg = entry.get("counter_reg")
        tag = f"{mod}.{reg}"
        width = entry.get("width_bits")
        threshold = entry.get("threshold")
        comparator = entry.get("comparator")
        direction = entry.get("counter_direction", "up")
        sat = entry.get("saturating_no_wrap")
        reach = entry.get("terminal_reachable")
        if not isinstance(width, int) or not isinstance(threshold, int):
            problems.append(f"{tag}: width_bits/threshold not integers ({width}/{threshold})")
            continue
        checked += 1
        # Representability: 2^width > threshold (load value for down-counters).
        if (1 << width) <= threshold:
            problems.append(
                f"{tag}: 2^{width}={1 << width} <= threshold {threshold} (NOT representable — dead-counter signature)"
            )
        if sat is not True:
            problems.append(f"{tag}: saturating_no_wrap != true ({sat})")
        if reach is not True:
            problems.append(f"{tag}: terminal_reachable != true ({reach})")
        if direction == "down":
            if comparator != "==0":
                problems.append(f"{tag}: down-counter comparator {comparator!r} (expected '==0')")
        else:
            # up-counter: '==' with 2^width<=threshold is THE dead-counter bug; more
            # generally the invariant requires '>='.
            if comparator != ">=":
                problems.append(f"{tag}: up-counter comparator {comparator!r} (expected '>=' — '==' risks a dead escape)")

    # Teeth (C3M G-C3L-4): live cross-verify EVERY manifest entry against its
    # own source_files — not just M03/M07. For each entry we DERIVE the expected
    # live tokens FROM THE MANIFEST ROW (reg name + width_msb_lsb + comparator +
    # threshold), so the manifest can never silently drift from the modules and a
    # newly-added counter (e.g. M11 this round) is covered automatically. Three
    # live assertions per entry:
    #   (1) the reg appears at its manifest width  (<reg> ... [msb:0])
    #   (2) the reg appears with its manifest comparator
    #       up   -> <reg> (...) >=      down -> <reg> (...) == 0
    #   (3) NEGATIVE dead-signature: for an up-counter the live text must NOT
    #       carry `<reg> (...) == <threshold>` on any line UNLESS that line is
    #       flagged closed-bug prose (was/old/prior/closed/dead/bug/never/...),
    #       which is how a fixed module documents the OLD bug it replaced.
    _CLOSED_BUG_KW = re.compile(
        r"was|old|prior|closed|dead|bug|never|unrepresentable|hardened|retired|"
        r"G-?C3[A-Z]|C3[FGH]",
        re.IGNORECASE,
    )
    n_live_verified = 0
    for entry in counters:
        mod = entry.get("module")
        reg = entry.get("counter_reg")
        wml = entry.get("width_msb_lsb") or ""
        direction = entry.get("counter_direction", "up")
        threshold = entry.get("threshold")
        srcs = entry.get("source_files") or []
        tag = f"{mod}.{reg}"
        if not mod or not reg:
            continue
        # concat all source files that exist under DESIGN_ROOT.
        blob = ""
        opened = 0
        for rel in srcs:
            p = DESIGN_ROOT / rel
            if p.exists():
                blob += "\n" + p.read_text()
                opened += 1
        if opened == 0:
            problems.append(f"{tag}: none of its source_files could be opened (live cross-verify vacuous)")
            continue
        n_live_verified += 1
        reg_re = re.escape(reg)
        # (1) width adjacency, derived from width_msb_lsb like "[13:0]".
        m = re.match(r"\[\s*(\d+)\s*:\s*(\d+)\s*\]", wml)
        if m:
            width_re = reg_re + r"\s*\[\s*" + m.group(1) + r"\s*:\s*" + m.group(2) + r"\s*\]"
            if not re.search(width_re, blob):
                problems.append(f"{tag}: live source_files do NOT contain width {wml} (manifest drift)")
        else:
            problems.append(f"{tag}: width_msb_lsb {wml!r} unparseable")
        # (2) comparator adjacency.
        if direction == "down":
            cmp_re = reg_re + r"\s*(?:\[[^\]]*\])?\s*==\s*0"
            cmp_lbl = "==0"
        else:
            cmp_re = reg_re + r"\s*(?:\[[^\]]*\])?\s*>="
            cmp_lbl = ">="
        if not re.search(cmp_re, blob):
            problems.append(f"{tag}: live source_files do NOT contain compare {cmp_lbl} (manifest drift)")
        # (3) negative dead-signature for up-counters (line-aware).
        if direction != "down" and isinstance(threshold, int):
            dead_re = re.compile(
                reg_re + r"\s*(?:\[[^\]]*\])?\s*==\s*(?:\d+'d)?" + str(threshold) + r"\b"
            )
            for ln in blob.splitlines():
                if dead_re.search(ln) and not _CLOSED_BUG_KW.search(ln):
                    problems.append(
                        f"{tag}: LIVE dead-counter signature '== {threshold}' on an up-counter "
                        f"(non-prose line): {ln.strip()[:80]}"
                    )
                    break

    ev = {
        "counter_entries": len(counters),
        "counters_checked": checked,
        "modules": sorted({e.get("module") for e in counters if e.get("module")}),
        "live_cross_verified_count": n_live_verified,
        "live_cross_verify_scope": "ALL entries (C3M G-C3L-4; was M03/M07-only)",
    }
    if problems:
        return c.fail("; ".join(problems), **ev)
    return c.ok(
        f"all {checked} counter entries representable/reachable per manifest invariant; "
        f"all {n_live_verified} entries live-cross-verified (width+compare match, no up-counter "
        f"dead-signature) against their module source_files (no drift)",
        **ev,
    )


# --------------------------------------------------------------------------
# Driver
# --------------------------------------------------------------------------
ALL_CHECKS = (
    check_yaml_parse,
    check_field_sums,
    check_dual_mailbox,
    check_field_conservation,
    check_narrowing_boundary,
    check_epoch_uniqueness,
    check_rdl_elaborate,
    check_addr_prot_anchor,
    check_first_fault_event,
    check_cross_authority,
    check_envelope_and_home,
    check_envelope_fields,
    check_module_tree_home,
    check_connection_graph,
    check_producer_epoch_source,
    check_m02_epoch_fanout,
    check_leg_clock_cdc_consistency,
    check_fill_and_member_order,
    check_m01_producer_sinks,
    check_envelope_field_cross_authority,
    check_m05_derived_view,
    check_epoch_driver_graph,
    check_counter_manifest,
)


def run_gate() -> dict:
    results = [fn().to_dict() for fn in ALL_CHECKS]
    n_ok = sum(1 for r in results if r["status"] == "ok")
    n_fail = sum(1 for r in results if r["status"] == "fail")
    n_err = sum(1 for r in results if r["status"] == "error")
    # Gate PASS only if every check is ok (fail-closed on error too).
    verdict = "PASS" if (n_fail == 0 and n_err == 0) else "FAIL"
    return {
        "gate": "semantic_contract",
        "design": "gpgpu_chiplets",
        "round": "g3_round_c3m",
        # NOTE: intentionally NO wall-clock timestamp. This evidence file's sha256
        # is tracked in mas.json outputs[]; a volatile timestamp would drift the
        # freshness hash on every gate run and never reach a fixed point. Provenance
        # comes from the "round" tag above + the mas.json round block + git history.
        "deterministic": True,
        "verdict": verdict,
        "summary": {"ok": n_ok, "fail": n_fail, "error": n_err, "total": len(results)},
        "checks": results,
        "note": (
            "This gate is deterministic and license-free. It is SEPARATE from and "
            "COMPLEMENTARY to verify_mas_outputs.py, which is a hash-only freshness "
            "gate (byte-equality vs recorded sha256) and does NOT parse content. "
            "ready-for-rtl requires BOTH: freshness PASS AND semantic-contract PASS."
        ),
    }


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="gpgpu_chiplets semantic-contract gate (C3E M-B)")
    ap.add_argument(
        "--out",
        default=str(DESIGN_ROOT / "mas" / "semantic_contract_gate_evidence.json"),
        help="evidence JSON output path",
    )
    ap.add_argument("--quiet", action="store_true", help="suppress per-check stdout")
    args = ap.parse_args(argv)

    report = run_gate()

    out_path = Path(args.out)
    out_text = json.dumps(report, indent=2, ensure_ascii=True) + "\n"
    out_path.write_text(out_text)
    # Record the evidence file's own content digest for the mas.json outputs[] entry.
    report_digest = _sha256_text(out_text)

    if not args.quiet:
        for r in report["checks"]:
            mark = {"ok": "PASS", "fail": "FAIL", "error": "ERR "}[r["status"]]
            print(f"  [{mark}] {r['check_id']}  {r['title']}")
            if r["status"] != "ok":
                print(f"         -> {r['detail']}")
        s = report["summary"]
        print(f"\nsemantic-contract gate: {report['verdict']}  "
              f"(ok={s['ok']} fail={s['fail']} error={s['error']} / {s['total']})")
        print(f"evidence: {out_path}")
        print(f"evidence_sha256: {report_digest}")

    return 0 if report["verdict"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
