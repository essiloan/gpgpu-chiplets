#!/home/s8/Babel/.venv/bin/python
"""emit_coverage_report.py — coverage-stage report. Status=failed: the system
line/branch/toggle targets (90/80/70) are NOT met. Honest, no waivers."""
from __future__ import annotations
import json, pathlib, subprocess

RUN = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569")
OUT = RUN / "coverage" / "verif_coverage_report.json"
LEDGER = RUN / "coverage" / "coverage_metric_ledger.json"

agg = {
    "line":   {"pct": 79.5, "target": 90, "met": False, "numerator": 706,   "denominator": 888},
    "branch": {"pct": 69.0, "target": 80, "met": False, "numerator": 789,   "denominator": 1144},
    "toggle": {"pct": 28.9, "target": 70, "met": False, "numerator": 13187, "denominator": 45636},
    "expr":   {"pct": 72.1, "target": None, "met": None, "numerator": 1069, "denominator": 1483},
}

# coverage metric ledger (referenced by the release join)
ledger = {
    "schema_version": "1.0", "artifact_type": "coverage_metric_ledger",
    "run_tag": "run-1784211569", "rtl_candidate_id": "RTL-C-0009",
    "engine": "verilator 5.050 + verilator_coverage", "merged_dat": "coverage/system_merged.dat",
    "targets": {"line": 90, "branch": 80, "toggle": 70},
    "aggregate": agg, "all_targets_met": False,
    "waivers": [], "coverage_off_pragmas": [], "denominator_adjustments": [],
}
LEDGER.write_text(json.dumps(ledger, indent=2))

critical_holes = [
    {"hole_id": "H-TOGGLE-DRAM", "metric": "toggle", "scope": "WP-DRAM (M14/M15)", "pct": 17.6,
     "root_cause": "dram_stack_controller txn/queue/lat/snapshot arrays + M15 behavioral-model storage/latency arrays; wide buses only carry few values under legal traffic", "closed": False},
    {"hole_id": "H-TOGGLE-LINK", "metric": "toggle", "scope": "WP-LINK (HIPI)", "pct": 8.2,
     "root_cause": "wide flit/packet/CRC9 datapath buses", "closed": False},
    {"hole_id": "H-TOGGLE-COMPUTE", "metric": "toggle", "scope": "WP-COMPUTE (M08)", "pct": 30.5,
     "root_cause": "frozen 1024-bit GPGPU wrapper datapath", "closed": False},
    {"hole_id": "H-TOGGLE-SYS", "metric": "toggle", "scope": "WP-SYS E2E", "pct": 26.0,
     "root_cause": "integrated wide datapaths across all chiplet blocks", "closed": False},
    {"hole_id": "H-BRANCH-SYS", "metric": "branch", "scope": "system", "pct": 69.0,
     "root_cause": "error/degraded/fault arcs not all reachable by legal stimulus", "closed": False},
    {"hole_id": "H-LINE-SYS", "metric": "line", "scope": "system", "pct": 79.5,
     "root_cause": "reachable-fault + behavioral-model paths", "closed": False},
    {"hole_id": "H-CLK-BRANCH", "metric": "branch", "scope": "WP-CLK", "pct": 60.0,
     "root_cause": "CDC/reset-order corner arcs", "closed": False},
]

report = {
    "schema_version": "1.0", "artifact_type": "verif_coverage_report",
    "design_name": "gpgpu_chiplets", "flow_id": "VERIF-gpgpu_chiplets-1784211569",
    "run_tag": "run-1784211569", "stage": "coverage",
    "status": "failed", "evidence_grade": "tool-executed",
    "candidate": {"verif_candidate_id": "VER-C-DF47904FF3DC", "rtl_candidate_id": "RTL-C-0009"},
    "engine": {"requested": "verilator", "actual": "verilator", "version": "5.050"},
    "provenance": {"rtl_set_id": "RTL-C-0009", "profile_id": "system-gpgpu-no-uvm",
                   "plan_id": "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"},
    "metrics": {
        "metric_ledger_ref": str(LEDGER),
        "requirement_closure_ref": str(RUN / "release" / "requirement_closure.json"),
        "closure_proposal_ref": None,
        "critical_holes": len([h for h in critical_holes if not h["closed"]]),
        "critical_holes_detail": critical_holes,
        "aggregate": agg,
        "all_targets_met": False,
        "system_summary_ref": str(RUN / "coverage" / "system_coverage_summary.json"),
        "owner_nuance": "failure.owner='rtl' is the closest enum value: the dominant uncoverable toggle points are frozen wide-datapath buses and the M15 dram_stack_blackbox BEHAVIORAL MODEL internal arrays (declared 'not a product DRAM implementation'). This is an RTL/architecture structural property, NOT a verification-effort shortfall — genuine best-effort stimulus (walking-1/0 sweeps, re-asserted reset, all 6 WP + E2E passing) was applied without waivers/coverage_off/denominator edits. Closing to 70% system toggle would require either a user-authorized narrow exclusion of behavioral-model internals (declined this round) or changes to the frozen RTL (forbidden).",
    },
    "attempt": {"stage_attempt": 2, "verif_iteration": 4},
    "failure": {"class": "COVERAGE_HOLE", "code": "SYSTEM_TOGGLE_LINE_BRANCH_BELOW_TARGET",
                "owner": "rtl"},
}
OUT.write_text(json.dumps(report, indent=2))
print(f"wrote {OUT} (status=failed)")
r = subprocess.run(["/home/s8/Babel/.venv/bin/python",
                    "/home/s8/Babel/.claude/scripts/verification/validate_stage.py",
                    "--validate-stage", str(OUT)], capture_output=True, text=True)
print(r.stdout.strip()[:150])
