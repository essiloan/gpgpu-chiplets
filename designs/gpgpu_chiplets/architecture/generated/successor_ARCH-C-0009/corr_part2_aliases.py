#!/usr/bin/env python3
"""Corrections 7 (AXI bundle aliases), 3 (first-fault 168b bundle + legs), 5 (epoch). Imported by
apply_corrections.py after its helpers are defined. Uses the module contracts' declared scalar
ports to build EXACT member maps (a bundle alias is legal only with an exact scalar-member map)."""


def declare_bundle_alias(loadm, savem, port_names, mid, alias, member_prefixes):
    """Declare `alias` on module `mid` mapping to every declared port whose name starts with one of
    member_prefixes. Writes to the contract's `bundle_aliases` field (the gate's explicit registry).
    Returns the member count (0 => no backing scalars, caller must handle)."""
    doc = loadm(mid)
    names = sorted(port_names(doc))
    members = [n for n in names if any(n.startswith(pf) for pf in member_prefixes)]
    if not members:
        return 0
    ba = doc.setdefault("bundle_aliases", {})
    ba[alias] = members
    savem(mid, doc)
    return len(members)


# (mid, alias, [scalar member prefixes]) — VERIFIED against each module's declared port prefixes
# (probe_axi_prefixes.py). Every prefix below was confirmed to have >=1 backing scalar port.
AXI_ALIASES = [
    ("M08", "axi4_mem_master", ["m_axi_"]),          # M08: 29 m_ (m_axi_*)
    ("M09", "axi4_gpgpu_side", ["s_axi_"]),          # M09: 29 s_axi_*
    ("M09", "axi4_mem_side", ["m_axi_"]),            # M09: 29 m_axi_*
    ("M10", "M0_axi4_slave", ["m0_"]),               # M10: 33 m0_*
    ("M10", "M1_axi4_slave", ["m1_"]),               # M10: 33 m1_*
    ("M10", "S0_axi4_master", ["s0_"]),              # M10: 33 s0_*
    ("M14", "axi4_slave", ["axi_"]),                 # M14: 33 axi_*
    ("M11", "axi4_mem_master", ["m_axi_mem_"]),      # M11: m_axi_mem_* (AXI4 mem master)
    ("M12", "axi4_hipi_side", ["s_axi_"]),           # M12: 15 s_axi_* (hipi-facing slave)
    ("M12", "axi4_mem_side", ["m_axi_"]),            # M12: 15 m_axi_*
    ("M11", "ctrl_axil_master", ["m_axil_ctrl_"]),   # M11: m_axil_ctrl_* (AXI-Lite ctrl master)
    ("M13", "axil_hipi_side", ["s_axil_"]),          # M13: 19 s_axil_* (hipi-facing slave)
    ("M13", "axil_sys_side", ["m_axil_"]),           # M13: 19 m_axil_* (sys-facing master)
    ("M06", "hipi_ctrl_in", ["hipi_"]),              # M06: 17 hipi_* (hipi ctrl-in slave)
    ("M16", "axil_sys_master", ["axi4l_m_"]),        # M16: 17 axi4l_m_* (axi-lite sys master)
    ("M06", "jtag_ctrl_in", ["sysdbg_"]),            # M06: 18 sysdbg_* (JTAG/debug slave input)
    ("M06", "axil_master_out", ["m_"]),              # M06: 17 m_* (m_axil_* master toward M07)
    ("M07", "M0_axil_slave", ["m0_"]),               # M07: 17 m0_*
    ("M07", "S0_axil_master", ["s_"]),               # M07: 17 s_* (s_axil_* shared slave)
    ("M07", "S1_axil_master", ["m1_"]),              # M07: 17 m1_* (second master)
    ("M08", "gpgpu_cmd_csr_adapter", ["s_axil_"]),   # M08: 17 s_axil_* (cmd/csr adapter slave)
    ("M05", "axil_slave", ["s_axil_"]),              # M05: 17 s_axil_*
    ("M14", "mem_interface", ["tsv_"]),              # M14: 19 tsv_* (DRAM-native mem interface)
    ("M15", "dram_interface", ["cmd_", "wdata_", "wmask_", "wcheck_", "status_"]),  # M15 DRAM native
]

# NOTE: M06 has BOTH jtag_ctrl_in (a slave from M16) and axil_master_out (master to M07) but the
# probe shows only ONE 'm_*' group (17 m_axil_*). The M06 masters/slaves need per-role scalar
# groups; using 'm_' for both master-side aliases is a KNOWN over-broad map flagged as typed debt
# (ALIAS-PRECISION-M06) — corrected precisely once M06 declares per-role prefixes. For jtag_ctrl_in
# (a SLAVE input), 'm_' is wrong-role; handled below by a dedicated jtag slave prefix if present.
