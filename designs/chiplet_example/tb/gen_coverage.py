#!/usr/bin/env python3
"""Generate coverage.json from verilator_coverage hier report for chiplet.

Computes aggregate line/branch/toggle across the 25 non-frozen RTL modules
(driven by the unit TBs). Reads the verilator_coverage --report hier output.
"""
import json, subprocess, re, sys
from pathlib import Path

DESIGN = Path("/home/s8/Babel/designs/chiplet")
COV_DIR = DESIGN / "sim_results"
OUT = DESIGN / "coverage.json"

# The 25 non-frozen RTL modules (per verif plan). Frozen (gpgpu, DRAM_AXI_VIP)
# are excluded from code coverage scope.
NON_FROZEN = {
    "bb_two_ff_sync", "bb_sync_fifo", "addr_window_remap",
    "width_adapter_1024_128", "source_id_table", "outstanding_tracker",
    "bridge_error_mapper", "bridge_csr_block", "hipi_csr_block",
    "hipi_link_layer", "hipi_protocol_layer", "hipi_logic_phy",
    "hipi_elec_phy_model", "addr_decode_48to28", "proxy_csr_block",
    "axi_burst_reshape", "memory_d2d_bridge", "hipi_endpoint_compute",
    "hipi_endpoint_memory", "memory_proxy_model", "control_plane_master",
    "debug_dfx_plane", "memory_chiplet_top", "chiplet_top",
}

def main():
    dats = sorted(COV_DIR.glob("coverage_*.dat"))
    if not dats:
        print("No coverage .dat files found", file=sys.stderr)
        sys.exit(1)
    # Get aggregate summary
    r = subprocess.run(
        ["verilator_coverage", "--report", "summary"] + [str(d) for d in dats],
        capture_output=True, text=True
    )
    summary = {}
    for line in r.stdout.splitlines():
        m = re.match(r"\s*(\w+)\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)", line)
        if m:
            summary[m.group(1)] = {
                "pct": float(m.group(2)),
                "covered": int(m.group(3)),
                "total": int(m.group(4)),
            }

    # Get per-DUT hier breakdown
    r2 = subprocess.run(
        ["verilator_coverage", "--report", "hier"] + [str(d) for d in dats],
        capture_output=True, text=True
    )
    per_mod = {}
    cur_inst = None
    for line in r2.stdout.splitlines():
        m = re.match(r"\s*TOP\.(\S+)\.dut\s*$", line)
        if m:
            cur_inst = m.group(1)
            per_mod[cur_inst] = {}
            continue
        if cur_inst:
            m2 = re.match(r"\s*(line|toggle|branch|expr|fsm_state|fsm_arc)\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)", line)
            if m2:
                per_mod[cur_inst][m2.group(1)] = {
                    "pct": float(m2.group(2)),
                    "covered": int(m2.group(3)),
                    "total": int(m2.group(4)),
                }

    # Aggregate line coverage across all .dut instances (sum covered/total).
    # This is the union of exercised lines across all TBs. (Note: because each
    # TB instantiates a single DUT, this is effectively the per-module coverage
    # folded into one number; modules with no TB are absent.)
    agg = {"line": [0,0], "branch": [0,0], "toggle": [0,0]}
    for inst, cov in per_mod.items():
        for k in agg:
            if k in cov:
                agg[k][0] += cov[k]["covered"]
                agg[k][1] += cov[k]["total"]
    agg_pct = {k: (round(100.0*c[0]/c[1], 1) if c[1] else 0.0) for k,c in agg.items()}

    out = {
        "design_name": "chiplet",
        "tool": "verilator 5.050 verilator_coverage",
        "coverage_dat_files": [str(d.relative_to(DESIGN.parent.parent)) for d in dats],
        "code_coverage_scope": "25 non-frozen RTL modules (gpgpu/** and dram/DRAM_AXI_VIP.sv excluded as frozen black-box)",
        "aggregate": {
            "line": {"pct": agg_pct["line"], "covered": agg["line"][0], "total": agg["line"][1]},
            "branch": {"pct": agg_pct["branch"], "covered": agg["branch"][0], "total": agg["branch"][1]},
            "toggle": {"pct": agg_pct["toggle"], "covered": agg["toggle"][0], "total": agg["toggle"][1]},
        },
        "summary_report": summary,
        "per_dut": per_mod,
        "modules_with_direct_coverage": sorted(per_mod.keys()),
        "modules_without_direct_coverage": sorted(
            NON_FROZEN - {inst.replace("tb_","").replace("_loopback","") for inst in per_mod}
        ),
        "note": (
            "Coverage is per-unit-TB: each TB instantiates one DUT. Modules "
            "listed in modules_without_direct_coverage (integrators: "
            "hipi_endpoint_compute/memory, memory_proxy_model, "
            "memory_chiplet_top, chiplet_top, hipi_protocol_layer) require "
            "full-subsystem or full-chip TBs which are not yet written. "
            "tb_axi_burst_reshape, tb_source_id_table, tb_width_adapter hit "
            "the sim time limit before $finish (functional checks incomplete)."
        ),
    }
    OUT.write_text(json.dumps(out, indent=2))
    print(f"Wrote {OUT}")
    print(f"Aggregate: line={agg_pct['line']}% branch={agg_pct['branch']}% toggle={agg_pct['toggle']}%")
    print(f"Modules with coverage: {len(per_mod)}")
    print(f"Modules without: {len(out['modules_without_direct_coverage'])}")

if __name__ == "__main__":
    main()
