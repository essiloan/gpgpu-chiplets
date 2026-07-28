#!/home/s8/Babel/.venv/bin/python
"""audit_dft.py — synthesis-stage DFT readiness audit (bb-audit-dft-readiness).

Produces synth_dft_report.json (stage=dft). Profile-gated (synthesis refactor plan §9.4/§16):
  architecture-readiness — audit checklist only; manufacturing_test_claim=prohibited;
    netlist_transform=none (release candidate = logic candidate bytes).
  production-test — fail-closed DFT_ENGINE_UNAVAILABLE when Modus is not on PATH (this server).

No live EDA: the audit reads the MAS DFT intent + the sealed logic-candidate manifest and the
capability manifest. It NEVER fabricates scan/ATPG/DRC numbers. Outputs the synth_dft_report
envelope shape (the stage-artifact hook schema-validates it).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from datetime import datetime, timezone
from pathlib import Path


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _probe_modus_available(root: str) -> tuple[str, bool]:
    """Use synth_preflight's manifest if present; else a conservative shutil.which + signature."""
    for cand in (Path(root) / ".claude" / "run_artifacts" / "synthesis_capability_manifest.json",
                 Path(root) / "designs" / "*" / "synthesis" / "capability_manifest.json"):
        for p in cand.parent.glob(cand.name) if cand.parent.exists() else []:
            try:
                m = json.loads(p.read_text())
                st = m.get("eda", {}).get("modus", {}).get("engine_capability_status") or \
                    ("available" if m.get("eda", {}).get("modus", {}).get("available") else "unavailable")
                return st, st == "available"
            except Exception:  # noqa: BLE001
                pass
    import shutil
    if not shutil.which("modus"):
        return "MODUS_NOT_ON_PATH", False
    return "MODUS_LICENSE_UNVERIFIED", False  # basename present but not smoke-tested


def _audit_research(mas: dict, rtl_files: list[str]) -> dict:
    """Walk the research-profile checklist from the MAS DFT intent + RTL reachability."""
    dft_section = mas.get("dft") or mas.get("test") or {}
    jtag = dft_section.get("jtag") or {}
    ieee1838 = dft_section.get("ieee_1838") or dft_section.get("die_stack_test") or {}

    # RTL reachability: scan JTAG/TAP/test-mode signal names across the RTL file set.
    rtl_blob = ""
    for rf in rtl_files:
        try:
            rtl_blob += "\n" + Path(rf).read_text(errors="replace")
        except OSError:
            pass
    jtag_reachable = bool(re.search(r"\b(TDI|TDO|TCK|TMS|TRST|tck|tdi|tdo|tms)\b", rtl_blob))
    scan_reachable = bool(re.search(r"\b(scan_en|scan_in|scan_out|test_mode|test_si|test_so|shift_en)\b", rtl_blob))
    icg_bypass = bool(re.search(r"\b(test_clk|test_rst|icg_bypass|clk_gate_test|scan_clk)\b", rtl_blob))

    gap_reasons = []
    if not jtag.get("spec_frozen") if isinstance(jtag, dict) else not jtag:
        gap_reasons.append("JTAG/TAP spec not frozen in MAS")
    if not jtag_reachable:
        gap_reasons.append("JTAG/TAP ports not reachable in RTL")
    if not scan_reachable:
        gap_reasons.append("scan enable / test-mode signals not reachable in RTL")
    if not icg_bypass:
        gap_reasons.append("test clock / reset / ICG bypass intent not evident in RTL")
    if not (dft_section.get("memory_test_boundary") or dft_section.get("dram_blackbox_test")):
        gap_reasons.append("memory/DRAM blackbox test boundary not declared")
    if not ieee1838:
        gap_reasons.append("IEEE 1838 die/stack access planning not declared")
    gap_reasons.append("Modus insertion/ATPG/DFT DRC/test-mode STA/shift-capture power not executed (research profile)")

    return {
        "mode": "architecture-readiness",
        "insertion_status": "not_executed",
        "atpg_status": "not_executed",
        "architecture_intent_complete": len(gap_reasons) <= 1,  # only the expected Modus gap remains
        "jtag_reachability_reviewed": True,
        "manufacturing_test_claim": "prohibited",
        "netlist_transform": "none",
        "scan_chains": None,
        "dft_drc_violations": None,
        "atpg_fault_coverage_pct": None,
        "production_gap_reasons": gap_reasons,
    }


def build_report(*, root: str, design: str, flow_id: str, logic_candidate_id: str,
                 release_candidate_id: str, mode: str, mas_path: str, rtl_files: list[str],
                 design_iteration: int = 1, capability_manifest_path: str | None = None) -> dict:
    engine_status, modus_available = _probe_modus_available(root)

    if mode == "production-test":
        if not modus_available:
            metrics = {"mode": "production-test", "insertion_status": "not_executed",
                       "atpg_status": "not_executed", "engine_status": engine_status,
                       "architecture_intent_complete": None, "jtag_reachability_reviewed": None,
                       "manufacturing_test_claim": "not_claimed", "netlist_transform": "none",
                       "scan_chains": None, "dft_drc_violations": None,
                       "atpg_fault_coverage_pct": None,
                       "production_gap_reasons": [f"DFT_ENGINE_UNAVAILABLE ({engine_status})"]}
            failure = {"class": "DFT", "code": "DFT_ENGINE_UNAVAILABLE",
                       "owner": "environment/user"}
            status = "blocked"
            evidence_grade = "architecture-only"
        else:
            raise SystemExit("production-test DFT requires bb-invoke-modus (not implemented in Stage 0)")
    else:
        mas = json.loads(Path(mas_path).read_text()) if mas_path and Path(mas_path).is_file() else {}
        metrics = _audit_research(mas, rtl_files)
        metrics["engine_status"] = engine_status
        failure = None
        status = "passed"
        evidence_grade = "architecture-only"

    manifest_hash = hashlib.sha256(
        (json.dumps(metrics, sort_keys=True) + (capability_manifest_path or "")).encode()
    ).hexdigest()[:16]
    report = {
        "schema_version": "1.0",
        "artifact_type": "synth_dft_report",
        "design_name": design,
        "flow_id": flow_id,
        "stage": "dft",
        "status": status,
        "evidence_grade": evidence_grade,
        "candidate": {"logic_candidate_id": logic_candidate_id,
                      "release_candidate_id": release_candidate_id,
                      "parent_logic_candidate_id": logic_candidate_id,
                      "netlist_transform": metrics["netlist_transform"],
                      "candidate_build_id": None, "candidate_netlist_sha256": None},
        "engine": {"requested": "modus", "actual": "deterministic_audit" if mode != "production-test" else "modus",
                   "version": None, "capability_probe_id": manifest_hash},
        "provenance": {"rtl_set_id": None, "constraint_set_id": None, "library_set_id": None,
                       "physical_context_set_id": None, "power_intent_set_id": None,
                       "activity_set_id": None, "dft_set_id": f"dft-{manifest_hash}"},
        "inputs": [{"path": mas_path, "sha256": hashlib.sha256(Path(mas_path).read_bytes()).hexdigest()}
                   ] if mas_path and Path(mas_path).is_file() else [],
        "outputs": [],
        "metrics": metrics,
        "attempt": {"stage_attempt": 1, "design_iteration": design_iteration},
        "failure": failure or {"class": None, "code": None, "owner": None},
        "change_request": None,
        "lesson_candidates": [],
        "run_manifest": capability_manifest_path,
        "built_at": _now(),
    }
    return report


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis DFT readiness audit → synth_dft_report.json.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", required=True)
    ap.add_argument("--logic-candidate-id", required=True)
    ap.add_argument("--release-candidate-id", required=True)
    ap.add_argument("--mode", required=True, choices=["architecture-readiness", "production-test"])
    ap.add_argument("--mas", default=None)
    ap.add_argument("--rtl-file", action="append", default=[])
    ap.add_argument("--design-iteration", type=int, default=1)
    ap.add_argument("--capability-manifest", default=None)
    ap.add_argument("--out", default=None)
    args = ap.parse_args()
    report = build_report(root=args.root, design=args.design, flow_id=args.flow_id,
                          logic_candidate_id=args.logic_candidate_id,
                          release_candidate_id=args.release_candidate_id, mode=args.mode,
                          mas_path=args.mas, rtl_files=args.rtl_file,
                          design_iteration=args.design_iteration,
                          capability_manifest_path=args.capability_manifest)
    out = Path(args.out) if args.out else Path(args.root) / "designs" / args.design / "synthesis" / "dft" / "synth_dft_report.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    # production-test with no Modus → non-zero (typed blocker)
    return 1 if (args.mode == "production-test" and report["status"] == "blocked") else 0


if __name__ == "__main__":
    raise SystemExit(main())
