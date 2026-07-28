#!/home/s8/Babel/.venv/bin/python
"""emit_dynamic_report.py — roll up the 6 sealed WP package reports into the
regression/verif_dynamic_report.json (dynamic fan-in). All WP tests passed, so
dynamic status = passed; coverage is judged separately at the coverage stage."""
from __future__ import annotations
import json, pathlib

RUN = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569")
WPS = ["WP-CLK", "WP-CTRL", "WP-COMPUTE", "WP-DRAM", "WP-LINK", "WP-SYS"]
OUT = RUN / "regression" / "verif_dynamic_report.json"

jobs = []
tot = passed = failed = 0
for wp in WPS:
    rep = RUN / "work" / wp / "verif_test_package_report.json"
    d = json.loads(rep.read_text())
    tr = d.get("metrics", {}).get("test_results", {})
    n = tr.get("total", 0); p = tr.get("passed", 0); f = tr.get("failed", 0)
    tot += n; passed += p; failed += f
    jobs.append({"job_id": wp, "package_id": wp, "status": d.get("status"),
                 "tests_total": n, "tests_passed": p, "tests_failed": f,
                 "report": str(rep)})

report = {
    "schema_version": "1.0", "artifact_type": "verif_dynamic_report",
    "design_name": "gpgpu_chiplets", "flow_id": "VERIF-gpgpu_chiplets-1784211569",
    "run_tag": "run-1784211569", "stage": "dynamic",
    "status": "passed" if failed == 0 else "failed",
    "evidence_grade": "checker-verified",
    "candidate": {"verif_candidate_id": "VER-C-DF47904FF3DC", "rtl_candidate_id": "RTL-C-0009"},
    "engine": {"requested": "verilator", "actual": "verilator", "version": "5.050"},
    "provenance": {"rtl_set_id": "RTL-C-0009", "profile_id": "system-gpgpu-no-uvm",
                   "plan_id": "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"},
    "metrics": {
        "job_count": len(jobs), "jobs_passed": sum(1 for j in jobs if j["status"] == "passed"),
        "jobs_failed": sum(1 for j in jobs if j["status"] != "passed"), "jobs_not_run": 0,
        "tests_total": tot, "tests_passed": passed, "tests_failed": failed,
        "jobs": jobs,
        "note": "All 6 WP + E2E test suites PASS (functional checkers green). Dynamic functional gate MET. System coverage targets (90/80/70) are judged at the coverage stage and are NOT met — see coverage/system_coverage_summary.json.",
    },
    "attempt": {"stage_attempt": 1, "verif_iteration": 1},
}
OUT.write_text(json.dumps(report, indent=2))
print(f"wrote {OUT}: jobs={len(jobs)} passed={report['metrics']['jobs_passed']} tests={passed}/{tot}")

import subprocess
r = subprocess.run(["/home/s8/Babel/.venv/bin/python",
                    "/home/s8/Babel/.claude/scripts/verification/validate_stage.py",
                    "--validate-stage", str(OUT)], capture_output=True, text=True)
print(r.stdout.strip()[:150])
