#!/home/s8/Babel/.venv/bin/python
"""render_gate_config.py — informational Phase-1 renderer for bb-gate.

NOT on the enforcement path (the SKILL says "Phase 1 render: no-op — gate_runner.py
consumes the artifact JSON directly"). This helper returns a human description of which
checks will run, the schema filename, and a summary of the artifact, so the agent can
narrate the gate before invoking gate_runner.py.
"""
import argparse
import json
from pathlib import Path

SCHEMA_BY_GATE = {
    "rtl": "rtl_artifact.schema.json",
    "test": "test_report.schema.json",
    "synth": "synth_report.schema.json",
    "pd": "pd_report.schema.json",
    "architecture": "architecture_static_report.schema.json",
}
PASS_CRITERIA = {
    "rtl": "lint 0 error + file_list valid + modules non-empty",
    "test": "functional 100 + line 100 + branch>=95 + toggle>=90 + all tests pass",
    "synth": "WNS>=0 all corners + area>0 + cell_count>0 + CDC clean + RDC clean(split) + LEC match + not-partial + hold_separated + timing_unit_normalized + power-unknown-not-zero + DFT claim boundary + candidate identity + unconstrained accounted + lessons (Stage-0 fields default-pass for legacy)",
    "pd": "DRC 0 + LEC match (lec_match canonical) + timing all corners met + GDS exists + physverify ok + rail IR/power evidence + EM clean (em_evidence_status=parsed; unparsed!=0) + evidence_grade declared + lessons captured (IR<35mV + lvs/lec drift warnings)",
    "architecture": "status pass + gate_summary.gate_pass + 0 CRITICAL + 0 HIGH + reverse_coverage all pass + no unknown/partial/tool_error + candidate identity consistent + every check carries a population/reverse-coverage denominator (high<=2 leniency retired; mutation-demonstrated is the target grade)",
}


def render_config(gate_type, artifact_path=None):
    cfg = {
        "gate_type": gate_type,
        "artifact_schema": SCHEMA_BY_GATE.get(gate_type, "?"),
        "pass_criteria": PASS_CRITERIA.get(gate_type, "?"),
    }
    if artifact_path and Path(artifact_path).is_file():
        try:
            art = json.loads(Path(artifact_path).read_text())
            cfg["artifact_summary"] = {
                "design_name": art.get("design_name"),
                "top_module": art.get("top_module"),
                "keys": sorted(art.keys()),
                "module_count": len(art.get("modules", [])) if isinstance(art.get("modules"), list) else None,
            }
        except json.JSONDecodeError:
            cfg["artifact_summary"] = {"error": "JSON decode failed"}
    return cfg


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("gate_type", choices=list(SCHEMA_BY_GATE))
    ap.add_argument("artifact", nargs="?")
    a = ap.parse_args()
    print(json.dumps(render_config(a.gate_type, a.artifact), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
