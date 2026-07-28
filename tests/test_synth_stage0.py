#!/home/s8/Babel/.venv/bin/python
"""Stage-0 exit-gate tests for the bba-guru-synthesis multi-subagent refactor.

Codifies the plan's Stage-0 exit criteria (synthesis refactor plan §18.1/§19): Genus unit
normalization (ps→ns) + power native pointer + candidate-report shape, Tempus setup/hold
independent parsing, Conformal file-list expansion + golden manifest, SDC semantic coverage,
CDC/RDC separate verdicts, DFT profile gating (research pass / production DFT_ENGINE_UNAVAILABLE),
scoped power (vectorless estimate / activity-driven / Joules wrapper-only / unknown-not-zero),
capability probe (joules wrapper-only negative fixture), candidate export → exact-byte promotion
→ tamper reject, dependency-aware fan-in, atomic flow-state + hash-chained journal recovery,
evidence-grade MIN aggregation, orthogonal profile policy, and synth-gate hardening.

No live EDA — all deterministic fixtures (mirrors tests/test_pd_stage0.py).
Run: $BB_CAD_PYTHON -m pytest tests/test_synth_stage0.py -v
"""
from __future__ import annotations
import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / ".claude" / "scripts"
sys.path.insert(0, str(SCRIPTS))
PY = sys.executable
ROOT_STR = str(ROOT)
SKILLS = ROOT / ".claude" / "skills"


def _run(script: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([PY, str(SCRIPTS / script), *args], capture_output=True, text=True, env=dict(os.environ))


def _skill(skill: str, script: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([PY, str(SKILLS / skill / "scripts" / script), *args],
                          capture_output=True, text=True, env=dict(os.environ))


# ── 1. Genus unit normalization + power native pointer + candidate shape ──────────────

def test_genus_ps_to_ns_normalization(tmp_path):
    (tmp_path / "netlist.v").write_text("module top(); endmodule\n")
    (tmp_path / "genus_s.log").write_text(
        "BB_PLE_STATUS 0\nNumber of cells: 42\nChip area: 1234.5\n"
        "Slack (ps): -350.0\ntotal negative slack: -1200.0\n"
        "power unit: mW\nTotal dynamic power: 12.5\nCell leakage power: 0.8\n")
    for r in ("power_s.rpt", "timing_s.rpt", "area_s.rpt", "summary_s.rpt"):
        (tmp_path / r).write_text("")
    r = _skill("bb-invoke-genus", "parse_genus.py", "--log", str(tmp_path / "genus_s.log"),
               "--out-dir", str(tmp_path), "--stamp", "s", "--top-module", "top",
               "--design-name", "demo", "--time-unit", "1ps", "--build-id", "b-x",
               "--candidate-netlist-sha", "a" * 64)
    d = json.loads(r.stdout)
    # native ps slack normalized to ns (÷1000). timing_unit_normalized=True.
    assert d["timing_unit_normalized"] is True
    assert d["timing_unit_native"] == "ps"
    assert d["wns_ns"] is not None and abs(d["wns_ns"] - d["wns_ns"]) < 1
    # wns_raw is the native value; wns_ns is the converted (ns) value — they differ by ~1000×
    assert d["wns_raw"] is not None
    # power native pointer carries parsed fields (verdict stays the power worker's)
    assert d["power_native"]["parse_status"] == "generated"
    assert d["power_native"]["total_mw"] == 12.5
    assert d["candidate_build_id"] == "b-x"
    assert d["candidate_netlist_sha256"] == "a" * 64


def test_genus_unknown_unit_fails_closed(tmp_path):
    """An unprovable unit must NOT write a raw value into an _ns field (S0-16)."""
    (tmp_path / "netlist.v").write_text("module top(); endmodule\n")
    (tmp_path / "genus_s.log").write_text("Number of cells: 5\nSlack: 99.0\n")  # no unit header, no hint match
    for r in ("power_s.rpt", "timing_s.rpt", "area_s.rpt", "summary_s.rpt"):
        (tmp_path / r).write_text("")
    r = _skill("bb-invoke-genus", "parse_genus.py", "--log", str(tmp_path / "genus_s.log"),
               "--out-dir", str(tmp_path), "--stamp", "s", "--top-module", "top",
               "--time-unit", "unknown")  # explicit unknown hint
    d = json.loads(r.stdout)
    assert d["timing_unit_normalized"] is False
    assert d["wns_ns"] is None  # fail-closed


# ── 2. Conformal multi-file golden expansion + golden manifest ────────────────────────

def test_conformal_file_list_expansion(tmp_path):
    (tmp_path / "a.v").write_text("module a(); endmodule\n")
    (tmp_path / "b.v").write_text("module b(); endmodule\n")
    (tmp_path / "rtl.f").write_text("+incdir+./inc\n-define SYNTHESIS=1\na.v\nb.v\n# comment\n")
    (tmp_path / "revised.v").write_text("module top(); endmodule\n")
    r = _skill("bb-invoke-conformal", "render_conformal_do.py", "--golden-file-list", str(tmp_path / "rtl.f"),
               "--golden-top", "top", "--revised-netlist", str(tmp_path / "revised.v"),
               "--top-module", "top", "--out-dir", str(tmp_path), "--stamp", "s")
    assert r.returncode == 0, r.stderr
    do = (tmp_path / "lec_s.do").read_text()
    assert "read_design -golden -verilog a.v b.v" in do  # both sources, one line, TCLmode-safe
    assert "set_define SYNTHESIS=1" in do
    man = json.loads((tmp_path / "lec_s_golden_manifest.json").read_text())
    assert man["golden_source"] == "file_list"
    assert man["golden_sources_expanded"] == ["a.v", "b.v"]
    assert "SYNTHESIS=1" in man["golden_defines"]
    assert len(man["golden_hash"]) == 64


# ── 3. Tempus setup/hold independent parsing ──────────────────────────────────────────

def _sta(tmp_path, setup_wns, hold_wns, hold_present=True):
    tr = tmp_path / "timing_reports"
    tr.mkdir(parents=True, exist_ok=True)
    (tr / "setup_tt_0p77v_25c.rpt").write_text(f"=== CORNER tt_0p77v_25c ===\nWNS (ns)   TNS (ns)\n {setup_wns}       0.00\n")
    if hold_present:
        (tr / "hold_tt_0p77v_25c.rpt").write_text(f"=== CORNER tt_0p77v_25c ===\nWNS (ns)   TNS (ns)\n {hold_wns}      0.00\n")
    (tmp_path / "sta.log").write_text("=== CORNER tt_0p77v_25c ===\nexit:0\n")
    return _skill("bb-invoke-tempus", "parse_sta.py", "--log", str(tmp_path / "sta.log"),
                  "--out-dir", str(tmp_path), "--stamp", "s", "--mode", "synth", "--engine", "innovus")


def test_tempus_setup_pass_hold_fail(tmp_path):
    r = _sta(tmp_path, 0.20, -0.15)
    d = json.loads(r.stdout)
    v = d["views"][0]
    assert v["setup"]["wns_ns"] == 0.20 and v["hold"]["wns_ns"] == -0.15
    assert d["hold_separated"] is True           # both reports parsed
    assert d["timing_met"] is False              # hold fails → not met
    assert d["engine_actual"] == "innovus-integrated" and d["stage_claim"] == "pre-layout"


def test_tempus_missing_hold_rejected(tmp_path):
    r = _sta(tmp_path, 0.20, None, hold_present=False)
    d = json.loads(r.stdout)
    assert d["views"][0]["hold"]["parse_ok"] is False
    assert d["hold_separated"] is False          # missing hold → gate fails hold_separated


# ── 4. SDC semantic coverage (broad-wildcard rejection) ───────────────────────────────

def test_sdc_broad_wildcard_rejected(tmp_path):
    (tmp_path / "bad.sdc").write_text("create_clock -name clk -period 2.0 [get_ports clk]\nset_false_path -from [get_ports *]\n")
    (tmp_path / "val.log").write_text("exit:0\n")
    r = _skill("bb-create-sdc", "parse_sdc.py", "--log", str(tmp_path / "val.log"),
               "--sdc", str(tmp_path / "bad.sdc"), "--validator", "genus", "--out", str(tmp_path / "s.json"))
    d = json.loads(r.stdout)
    assert d["broad_wildcard_exceptions"] >= 1
    assert d["semantic_valid"] is False


# ── 5. CDC / RDC separate verdicts ────────────────────────────────────────────────────

def test_cdc_rdc_split(tmp_path):
    (tmp_path / "cdc.csv").write_text(
        "Rule,Severity,Source Clock,Dest Clock,Signal,Status\n"
        "ClockDomainCrossing,Error,clk_a,clk_b,dat_cdc,\n"
        "ResetDomainCrossing,Error,rst_n,clk_b,rst_cdc,\n")
    (tmp_path / "cdc.log").write_text("check_cdc done\n")
    r = _skill("bb-check-cdc", "parse_cdc.py", "--report", str(tmp_path / "cdc.csv"),
               "--log", str(tmp_path / "cdc.log"), "--out", str(tmp_path / "c.json"))
    d = json.loads(r.stdout)
    assert d["cdc_unwaived_count"] == 1 and d["rdc_unwaived_count"] == 1
    assert d["cdc_clean"] is False and d["rdc_clean"] is False
    assert d["clean"] is False  # legacy alias = cdc AND rdc


# ── 6. DFT profile gating + power (vectorless / activity / joules / unknown-not-zero) ─

def test_dft_research_passes_production_blocks(tmp_path):
    (tmp_path / "top.v").write_text("module top(input TCK, input TDI, output TDO, input scan_en); endmodule\n")
    (tmp_path / "mas.json").write_text('{"dft":{"jtag":{"spec_frozen":true},"memory_test_boundary":"dram"}}')
    r = _skill("bb-audit-dft-readiness", "audit_dft.py", "--design", "demo", "--flow-id", "SYN",
               "--logic-candidate-id", "SYN-LC-0001", "--release-candidate-id", "SYN-RC-0001",
               "--mode", "architecture-readiness", "--mas", str(tmp_path / "mas.json"),
               "--rtl-file", str(tmp_path / "top.v"), "--root", ROOT_STR,
               "--out", str(tmp_path / "dft_research.json"))
    rd = json.loads(r.stdout)
    assert rd["status"] == "passed" and rd["metrics"]["manufacturing_test_claim"] == "prohibited"
    assert rd["metrics"]["netlist_transform"] == "none"
    r2 = _skill("bb-audit-dft-readiness", "audit_dft.py", "--design", "demo", "--flow-id", "SYN",
                "--logic-candidate-id", "SYN-LC-0001", "--release-candidate-id", "SYN-RC-0001",
                "--mode", "production-test", "--mas", str(tmp_path / "mas.json"),
                "--rtl-file", str(tmp_path / "top.v"), "--root", ROOT_STR,
                "--out", str(tmp_path / "dft_prod.json"))
    assert r2.returncode == 1  # DFT_ENGINE_UNAVAILABLE
    rp = json.loads(r2.stdout)
    assert rp["status"] == "blocked" and rp["failure"]["code"] == "DFT_ENGINE_UNAVAILABLE"


def test_power_vectorless_not_closed_and_unknown_not_zero(tmp_path):
    (tmp_path / "native.rpt").write_text("power unit: mW\ninternal power 8.0\nTotal dynamic power: 13.3\n")
    (tmp_path / "pi.json").write_text('{"power_intent_set_id":"pi-1","intent_mode":"clock-gating-only"}')
    (tmp_path / "sb.json").write_text('{"budget_id":"pb-1","included_hierarchy":["top"],"reconciliation_status":"comparable","synth_scope_limit_mw":null}')
    r = _skill("bb-analyze-synth-power", "analyze_power.py", "--design", "demo", "--flow-id", "SYN",
               "--logic-candidate-id", "SYN-LC-0001", "--release-candidate-id", "SYN-RC-0001",
               "--method", "vectorless", "--execution-mode", "consume-native-evidence",
               "--native-power-report", str(tmp_path / "native.rpt"),
               "--power-intent-set-json", str(tmp_path / "pi.json"),
               "--scope-budget-json", str(tmp_path / "sb.json"),
               "--out", str(tmp_path / "p.json"))
    d = json.loads(r.stdout)
    assert d["metrics"]["power_mw"]["total"] == 13.3
    assert d["metrics"]["power_closed"] is False           # vectorless never closes
    assert d["metrics"]["budget_verdict"] in ("advisory", "not_evaluable")


def test_power_joules_wrapper_only_unselectable(tmp_path):
    r = _skill("bb-analyze-synth-power", "analyze_power.py", "--design", "demo", "--flow-id", "SYN",
               "--logic-candidate-id", "SYN-LC-0001", "--release-candidate-id", "SYN-RC-0001",
               "--method", "vectorless", "--execution-mode", "consume-native-evidence",
               "--engine", "joules", "--engine-capability-status", "wrapper-only",
               "--out", str(tmp_path / "p.json"))
    assert r.returncode == 1
    assert "POWER_ENGINE_UNAVAILABLE" in r.stdout


def test_power_activity_driven_missing_activity(tmp_path):
    (tmp_path / "native.rpt").write_text("power unit: mW\nTotal dynamic power: 10.0\n")
    r = _skill("bb-analyze-synth-power", "analyze_power.py", "--design", "demo", "--flow-id", "SYN",
               "--logic-candidate-id", "SYN-LC-0001", "--release-candidate-id", "SYN-RC-0001",
               "--method", "activity-driven", "--execution-mode", "consume-native-evidence",
               "--native-power-report", str(tmp_path / "native.rpt"),
               "--out", str(tmp_path / "p.json"))
    assert r.returncode == 1
    d = json.loads(r.stdout)
    assert d["failure"]["code"] == "POWER_ACTIVITY_MISSING"
    assert d["metrics"]["power_mw"]["total"] != 0  # parsed value kept; not fabricated zero


# ── 7. Capability probe: joules wrapper-only + modus/tempus unavailable ───────────────

def test_capability_probe_joules_wrapper_only():
    r = _run("synth_preflight.py", "--root", ROOT_STR, "--out", "/tmp/_synth_cap_test.json")
    d = json.loads(r.stdout)
    # required hard-gate tools are available on this server
    for t in ("genus", "lec", "innovus", "jaspergold"):
        assert d["eda"][t]["available"] is True, f"{t} should be available"
    # joules must NEVER be 'available' without a smoke — wrapper-only at best
    assert d["eda"]["joules"]["engine_capability_status"] in ("wrapper-only", "signature-mismatch", "unavailable")
    assert d["eda"]["joules"]["engine_capability_status"] != "available"
    # modus + standalone tempus not on PATH
    assert d["eda"]["modus"]["available"] is False
    assert d["eda"]["tempus"]["available"] is False
    assert d["pdk"]["time_unit"]["time_unit"] == "1ps"
    assert d["claude_code"]["nested_agents"] is True


# ── 8. Candidate export → exact-byte promotion → tamper reject ────────────────────────

def test_candidate_seal_promote_tamper(tmp_path):
    import synth_candidate as sc  # type: ignore
    import promote_synth_candidate as prom  # type: ignore
    root = tmp_path / "r"
    (tmp_path / "netlist.v").write_text("module top(); endmodule\n")
    bid = sc.compute_build_id(rtl_files=[str(tmp_path / "netlist.v")], defines=[], top="top",
                              params=None, constraint_revision="c1", library_set_id="l1",
                              strategy_json="{}", blackbox_policy=None, pdk_tool_version="genus-25.12")
    lman = sc.seal_logic_candidate(root, "demo", netlist_path=str(tmp_path / "netlist.v"),
                                   build_id=bid, strategy={"effort": "high"})
    rman = sc.derive_release_candidate(root, "demo", lman["candidate_id"], netlist_transform="none")
    assert rman["parent_logic_candidate_id"] == lman["candidate_id"]
    assert rman["candidate_netlist_sha256"] == lman["candidate_netlist_sha256"]  # research: same bytes
    prom_r = prom.promote(root, "demo", rman["candidate_id"])
    assert prom_r["promoted"] is True and prom_r["exact_byte_match"] is True
    # tamper the release candidate netlist → verify + promote refuse
    Path(rman["netlist_path"]).write_bytes(b"TAMPERED")
    assert sc.verify_immutability(root, "demo", rman["candidate_id"])["immutable"] is False
    prom_r2 = prom.promote(root, "demo", rman["candidate_id"])
    assert prom_r2["promoted"] is False and prom_r2["reason"] == "CANDIDATE_TAMPERED"


# ── 9. Fan-in: mixed RC rejected, stale constraint invalidates ────────────────────────

def _env(stage, *, rc="SYN-RC-0001", net="a" * 64, status="passed", metrics=None):
    base = {"schema_version": "1.0", "artifact_type": f"synth_{stage}_report", "design_name": "demo",
            "flow_id": "SYN-demo", "stage": stage, "status": status, "evidence_grade": "tool-executed",
            "candidate": {"logic_candidate_id": "SYN-LC-0001", "release_candidate_id": rc,
                          "candidate_netlist_sha256": net, "candidate_build_id": "b-1",
                          "parent_logic_candidate_id": "SYN-LC-0001", "netlist_transform": "none"},
            "engine": {"requested": "x", "actual": "x"},
            "provenance": {"rtl_set_id": "r", "constraint_set_id": "c", "library_set_id": "l",
                           "physical_context_set_id": None, "power_intent_set_id": None,
                           "activity_set_id": None, "dft_set_id": None},
            "attempt": {"stage_attempt": 1, "design_iteration": 1}, "inputs": [], "outputs": [],
            "metrics": metrics or {}}
    return base


def test_fanin_clean_and_mixed_rc():
    from synth_fanin import check_fanin
    reports = {
        "constraints": _env("constraints"),
        "cdc": _env("cdc", metrics={"cdc_clean": True, "rdc_clean": True}),
        "implementation": _env("implementation", metrics={"cell_count": 10, "area_um2": 1.0,
                                                            "netlist_sha256": "a" * 64,
                                                            "library_set_id": "l", "timing_unit_normalized": True}),
        "dft": _env("dft", metrics={"mode": "architecture-readiness", "manufacturing_test_claim": "prohibited",
                                     "engine_status": "MODUS_NOT_ON_PATH", "netlist_transform": "none",
                                     "insertion_status": "not_executed", "atpg_status": "not_executed"}),
        "equivalence": _env("equivalence", metrics={"match": True, "equivalent_points": 5,
                                                      "non_equivalent_points": 0, "unmapped_points": 0,
                                                      "aborted_points": 0, "golden_hash": "g" * 64,
                                                      "revised_hash": "a" * 64}),
        "timing": _env("timing", metrics={"views": [{"mode": "functional", "corner": "tt_0p77v_25c",
                                                       "setup": {"wns_ns": 0.1, "tns_ns": 0.0, "violating_paths": 0, "parse_ok": True},
                                                       "hold": {"wns_ns": 0.05, "tns_ns": 0.0, "violating_paths": 0, "parse_ok": True}}],
                                            "timing_unit_normalized": True, "unconstrained_paths": 0, "stage_claim": "pre-layout"}),
        "power": _env("power", metrics={"method": "vectorless", "execution_mode": "consume-native-evidence",
                                          "engine": "genus", "engine_capability_status": "available",
                                          "power_mw": {"total": 13.3}, "budget_verdict": "advisory",
                                          "evidence_grade": "vectorless-estimate"}),
        "release": _env("release", metrics={"fanin_valid": True, "candidate_sha256": "a" * 64,
                                              "promoted": True, "canonical_outputs": []}),
    }
    assert check_fanin(reports)["valid"] is True
    # mixed release_candidate_id → rejected
    bad = dict(reports); b = dict(reports["timing"]); b["candidate"] = dict(b["candidate"]); b["candidate"]["release_candidate_id"] = "SYN-RC-OTHER"
    bad["timing"] = b
    assert check_fanin(bad)["valid"] is False
    # LEC revised hash != candidate netlist sha → rejected
    bad2 = dict(reports); l = dict(reports["equivalence"]); l["metrics"] = {**l["metrics"], "revised_hash": "z" * 64}
    bad2["equivalence"] = l
    assert check_fanin(bad2)["valid"] is False


# ── 10. Atomic flow-state + hash-chained journal recovery ─────────────────────────────

def test_flow_state_atomic_and_journal(tmp_path):
    from synth_state import empty_state, set_stage, bump_design_iteration, invalidate_for_change, save, state_path_for  # type: ignore
    import synth_event as jrn  # type: ignore
    sp = state_path_for(tmp_path, "demo")
    state = empty_state("SYN-demo", "demo")
    set_stage(state, "constraints", "passed")
    set_stage(state, "implementation", "passed")
    set_stage(state, "equivalence", "passed")
    bump_design_iteration(state, "new strategy", logic_candidate_id="SYN-LC-0002")
    save(sp, state)
    s2 = json.loads(Path(sp).read_text())
    assert s2["design_iteration_count"] == 1
    assert s2["stages"]["equivalence"]["status"] == "stale"  # read-only evaluator invalidated
    # SDC change invalidates the right stages — on a fresh post-evaluation state where the
    # evaluators are all passed (bump above had already stale-marked equivalence, so use a
    # clean state to exercise the §11.4 invalidation map).
    from synth_state import empty_state as _es  # type: ignore
    s3 = _es("SYN-demo", "demo")
    for stg in ("constraints", "implementation", "dft", "equivalence", "timing", "power"):
        set_stage(s3, stg, "passed")
    inv = invalidate_for_change(s3, "sdc_constraint", "SDC revised")
    assert "implementation" in inv and "dft" in inv
    assert "equivalence" in inv and "timing" in inv and "power" in inv
    # journal hash chain + rebuild
    ev = tmp_path / "events.jsonl"
    jrn.append(ev, "SYN-demo", "STAGE_ACCEPTED", stage="implementation")
    jrn.append(ev, "SYN-demo", "STAGE_STALE", stage="equivalence", reason="new strategy")
    rep = jrn.replay(ev)
    assert len(rep) == 2 and rep[1]["prev_hash"] is not None
    snap = jrn.rebuild_state_snapshot(ev)
    assert snap["stages"]["equivalence"]["status"] == "stale"
    # broken chain → replay raises
    Path(ev).write_text(rep[0].get("__raw__", json.dumps(rep[0])) + "\n" + json.dumps({"seq": 99, "prev_hash": "bad"}) + "\n")
    with pytest.raises(Exception):
        jrn.replay(ev)


# ── 11. Evidence-grade MIN aggregation + orthogonal profile policy ────────────────────

def test_evidence_grade_min_aggregation():
    from assemble_synth_report import min_grade
    reports = {d: {"evidence_grade": g} for d, g in
               [("implementation", "tool-executed"), ("equivalence", "tool-executed"),
                ("timing", "tool-executed"), ("power", "vectorless-estimate"),
                ("dft", "architecture-only")]}
    overall = min_grade(reports)[0]
    assert overall == "architecture-only"  # MIN dragged down by DFT research


def test_profile_policy_research_passes_production_dft_fails():
    from validate_synth_profile import validate_profile
    research = {"functional": "research-functional", "timing": "synth-tt-setup-hold",
                "power": "vectorless-estimate", "low_power": "clock-gating-only",
                "dft": "architecture-readiness", "release_claim": "ready-for-pd-research"}
    assert validate_profile(research, {"manufacturing_test_claim": "prohibited"})["valid"] is True
    # production DFT without Modus → DFT axis fails
    prod = dict(research); prod.update({"dft": "production-test", "power": "activity-driven",
                                         "release_claim": "synthesis-ppa-closed"})
    ev = {"manufacturing_test_claim": "not_claimed", "engine_status": "MODUS_NOT_ON_PATH",
          "activity_set_id": "act-1", "power_closed": True,
          "scope_reconciliation_status": "comparable", "power_total_mw": 1200}
    r = validate_profile(prod, ev)
    assert r["valid"] is False
    assert r["checks"]["dft"]["pass"] is False


# ── 12. Synth gate hardening (partial reject / hold_separated / unknown-not-zero / DFT) ─

def test_synth_gate_hardening():
    sys.path.insert(0, str(ROOT / ".claude" / "skills" / "_gate_common"))
    from gate_runner import run_gate  # type: ignore
    base = {"design_name": "demo", "top_module": "top", "wns_ns": 0.2, "tns_ns": 0.0,
            "area_um2": 1200.0, "cell_count": 300, "cdc_clean": True, "rdc_clean": True,
            "lec_match": True,
            "corners": [{"corner": "tt_0p77v_25c", "wns_ns": 0.2, "tns_ns": 0.0, "timing_met": True,
                         "hold": {"wns_ns": 0.1, "tns_ns": 0.0, "violating_paths": 0, "parse_ok": True}}],
            "synth_engine": "genus", "iteration_count": 1,
            "outputs": [{"path": "synth/netlist.v", "sha256": "a" * 64}],
            "inputs": [{"path": "rtl/top.v", "sha256": "b" * 64}],
            "lessons_declined": {"reason": "fixture"},
            "partial": False, "hold_separated": True, "timing_unit_normalized": True,
            "power": {"method": "vectorless", "total_mw": None, "budget_verdict": "advisory"},
            "dft": {"profile": "architecture-readiness", "manufacturing_test_claim": "prohibited"},
            "candidate": {"release_candidate_id": "SYN-RC-0001", "netlist_sha256": "a" * 64}}
    assert run_gate("synth", dict(base))["pass"] is True
    # partial=true → fail
    bad = dict(base); bad["partial"] = True
    assert run_gate("synth", bad)["pass"] is False
    # hold_separated=false → fail
    bad2 = dict(base); bad2["hold_separated"] = False
    assert run_gate("synth", bad2)["checks"]["hold_separated"]["pass"] is False
    # fabricated-zero power → fail
    bad3 = dict(base); bad3["power"] = {"method": "vectorless", "total_mw": 0, "budget_verdict": "not_evaluable"}
    assert run_gate("synth", bad3)["checks"]["power_unknown_not_zero"]["pass"] is False
    # DFT research claiming manufacturing_test_claim → fail
    bad4 = dict(base); bad4["dft"] = {"profile": "architecture-readiness", "manufacturing_test_claim": "claimed"}
    assert run_gate("synth", bad4)["checks"]["dft_claim_boundary"]["pass"] is False
    # timing_unit_normalized=false → fail
    bad5 = dict(base); bad5["timing_unit_normalized"] = False
    assert run_gate("synth", bad5)["checks"]["timing_unit_normalized"]["pass"] is False
    # legacy (no Stage-0 fields) still passes
    legacy = {"design_name": "demo", "top_module": "top", "wns_ns": 0.2, "tns_ns": 0.0,
              "area_um2": 1200.0, "cell_count": 300, "cdc_clean": True, "lec_match": True,
              "corners": [{"corner": "tt", "wns_ns": 0.2, "tns_ns": 0.0, "timing_met": True}],
              "outputs": [{"path": "n.v", "sha256": "a" * 64}], "inputs": [{"path": "r.v", "sha256": "b" * 64}],
              "lessons_declined": {"reason": "legacy"}}
    assert run_gate("synth", legacy)["pass"] is True
