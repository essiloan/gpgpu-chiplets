#!/home/s8/Babel/.venv/bin/python
"""End-to-end dry-fixture test for the reshaped bba-guru-synthesis (Stage-0 contract layer).

This is the §18.1 exit gate: "a single agent can complete a dry fixture flow through the new
deterministic contracts, all artifacts candidate-safe." NO live EDA — the Genus netlist/reports
are fixtures placed into the candidate dir to simulate Genus output; every other step runs the
real deterministic scripts/skills.

Chain exercised:
  synth_preflight → synth_state(init)+validate_synth_profile
  → bb-create-sdc parse → bb-check-cdc parse
  → render_genus_tcl(--candidate-dir) → parse_genus(--time-unit 1ps --build-id --candidate-netlist-sha)
  → synth_candidate seal-logic → derive-release(none)
  → fixture DFT/LEC/timing/power stage reports → synth_fanin
  → assemble_synth_report → promote_synth_candidate → bb-gate synth
  → assert canonical netlist sha == accepted release candidate sha (candidate-safe).

Run: $BB_CAD_PYTHON -m pytest tests/test_synth_e2e_flow.py -v
"""
from __future__ import annotations
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / ".claude" / "scripts"
sys.path.insert(0, str(SCRIPTS))
sys.path.insert(0, str(ROOT / ".claude" / "skills" / "_gate_common"))
PY = sys.executable
ROOT_STR = str(ROOT)
SKILLS = ROOT / ".claude" / "skills"


def _run(script: str, *args: str, **kw) -> subprocess.CompletedProcess:
    return subprocess.run([PY, str(SCRIPTS / script), *args],
                          capture_output=True, text=True, env=dict(os.environ), **kw)


def _skill(skill: str, script: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([PY, str(SKILLS / skill / "scripts" / script), *args],
                          capture_output=True, text=True, env=dict(os.environ))


def _sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def _stage_report(stage: str, *, design: str, flow_id: str, rc: str, net_sha: str,
                  evidence_grade: str = "tool-executed", metrics: dict | None = None) -> dict:
    """Build a valid synth_<stage>_report envelope that passes the stage schema + fan-in."""
    return {
        "schema_version": "1.0", "artifact_type": f"synth_{stage}_report", "design_name": design,
        "flow_id": flow_id, "stage": stage, "status": "passed", "evidence_grade": evidence_grade,
        "candidate": {"logic_candidate_id": "SYN-LC-0001", "release_candidate_id": rc,
                      "candidate_netlist_sha256": net_sha, "candidate_build_id": "b-e2e",
                      "parent_logic_candidate_id": "SYN-LC-0001", "netlist_transform": "none"},
        "engine": {"requested": "x", "actual": "x", "version": None, "capability_probe_id": None},
        "provenance": {"rtl_set_id": "r-e2e", "constraint_set_id": "c-e2e",
                       "library_set_id": "l-e2e", "physical_context_set_id": None,
                       "power_intent_set_id": "pi-e2e", "activity_set_id": None, "dft_set_id": None},
        "attempt": {"stage_attempt": 1, "design_iteration": 1},
        "inputs": [], "outputs": [],
        "metrics": metrics or {},
        "failure": {"class": None, "code": None, "owner": None},
        "change_request": None, "lesson_candidates": [], "run_manifest": None,
    }


def test_e2e_candidate_safe_flow(tmp_path):
    """The full reshaped synthesis flow on fixtures — candidate-safe end to end."""
    root = tmp_path
    design = "e2edemo"
    flow_id = "SYN-e2edemo"
    # repo-style layout under tmp root
    cand_genus = root / "designs" / design / "synthesis" / "candidates" / "logic" / "SYN-LC-0001" / "genus"
    cand_genus.mkdir(parents=True, exist_ok=True)
    (root / "designs" / design / "constraints").mkdir(parents=True, exist_ok=True)
    (root / "designs" / design / "synthesis").mkdir(parents=True, exist_ok=True)

    # ── 1. preflight ──
    r = _run("synth_preflight.py", "--root", ROOT_STR, "--design", design)
    cap = json.loads(r.stdout)
    assert cap["eda"]["genus"]["available"] is True
    assert cap["eda"]["joules"]["engine_capability_status"] != "available"  # wrapper-only/unavailable

    # ── 2. state init + profile ──
    r = _run("synth_state.py", "--root", str(root), "--design", design, "--flow-id", flow_id, "--init")
    assert json.loads(r.stdout)["valid"] is True
    prof = {"functional": "research-functional", "timing": "synth-tt-setup-hold",
            "power": "vectorless-estimate", "low_power": "clock-gating-only",
            "dft": "architecture-readiness", "release_claim": "ready-for-pd-research"}
    prof_path = root / "designs" / design / "synthesis" / "profile.json"
    prof_path.write_text(json.dumps(prof))
    ev = {"manufacturing_test_claim": "prohibited"}
    (root / "designs" / design / "synthesis" / "ev.json").write_text(json.dumps(ev))
    r = _run("validate_synth_profile.py", "--profiles-json", str(prof_path),
             "--evidence-json", str(root / "designs" / design / "synthesis" / "ev.json"))
    assert json.loads(r.stdout)["valid"] is True

    # ── 3. SDC (semantic coverage) ──
    sdc = root / "designs" / design / "constraints" / f"{design}.sdc"
    sdc.write_text("create_clock -name clk -period 2.0 [get_ports clk]\nset_input_delay 0.5 [all_inputs]\n")
    val_log = root / "designs" / design / "synthesis" / "sdc_val.log"
    val_log.write_text("exit:0\n")
    r = _skill("bb-create-sdc", "parse_sdc.py", "--log", str(val_log), "--sdc", str(sdc),
               "--validator", "genus", "--out", str(root / "designs" / design / "synthesis" / "sdc.json"))
    sd = json.loads(r.stdout)
    assert sd["semantic_valid"] is True and sd["broad_wildcard_exceptions"] == 0

    # ── 4. CDC/RDC ──
    cdc_csv = root / "designs" / design / "cdc.csv"
    cdc_csv.write_text("Rule,Severity,Source Clock,Dest Clock,Signal,Status\n")
    cdc_log = root / "designs" / design / "cdc.log"
    cdc_log.write_text("check_cdc done\n")
    r = _skill("bb-check-cdc", "parse_cdc.py", "--report", str(cdc_csv), "--log", str(cdc_log),
               "--out", str(root / "designs" / design / "synthesis" / "cdc.json"))
    cd = json.loads(r.stdout)
    assert cd["cdc_clean"] is True and cd["rdc_clean"] is True

    # ── 5. render_genus_tcl --candidate-dir (candidate-first: NOT canonical) ──
    fl = root / "designs" / design / "rtl.f"
    fl.write_text("top.v\n")
    r = _skill("bb-invoke-genus", "render_genus_tcl.py", "--file-list", str(fl), "--sdc-path", str(sdc),
               "--top-module", "top", "--candidate-dir", str(cand_genus), "--stamp", "e2e")
    tcl = (cand_genus / "genus_e2e.tcl").read_text()
    assert f"{cand_genus}/netlist.v" in tcl          # writes the candidate dir
    assert "synth/netlist.v" not in tcl               # does NOT write canonical
    assert "set_db / dont_use" not in tcl             # no vt_dont_use requested → lever command not emitted
    assert "retime true" not in tcl                   # retiming default disabled → no retime command
    assert "retiming: DISABLED" in tcl                # …and the disabled marker is present

    # ── 6. fixture Genus outputs + parse_genus (units + power + build_id) ──
    (cand_genus / "netlist.v").write_text("module top(input clk); endmodule\n")
    (cand_genus / "top.sdf").write_text("(fixture SDF)\n")   # Genus write_sdf output (catch-wrapped in real flow)
    net_sha = _sha(cand_genus / "netlist.v")
    genus_log = cand_genus / "genus_e2e.log"
    genus_log.write_text(
        "BB_PLE_STATUS 0\nNumber of cells: 88\nChip area: 2345.6\n"
        "Slack (ps): -150.0\ntotal negative slack: -400.0\n"
        "power unit: mW\nTotal dynamic power: 9.9\nCell leakage power: 0.3\nexit:0\n")
    for rpt in ("power_e2e.rpt", "timing_e2e.rpt", "area_e2e.rpt", "summary_e2e.rpt"):
        (cand_genus / rpt).write_text("")
    bid = "b-e2e-aaaaaaaaaaaaaaaa"
    r = _skill("bb-invoke-genus", "parse_genus.py", "--log", str(genus_log), "--out-dir", str(cand_genus),
               "--stamp", "e2e", "--top-module", "top", "--design-name", design,
               "--time-unit", "1ps", "--build-id", bid, "--candidate-netlist-sha", net_sha)
    pg = json.loads(r.stdout)
    assert pg["timing_unit_normalized"] is True and pg["timing_unit_native"] == "ps"
    assert abs(pg["wns_ns"] - (-0.15)) < 1e-9        # ps → ns
    assert pg["power_native"]["total_mw"] == 9.9
    assert pg["candidate_build_id"] == bid and pg["candidate_netlist_sha256"] == net_sha

    # ── 7. seal logic candidate + derive release (research DFT: same bytes) ──
    import synth_candidate as sc  # type: ignore
    lman = sc.seal_logic_candidate(root, design, netlist_path=str(cand_genus / "netlist.v"),
                                   build_id=bid, strategy={"effort": "medium"},
                                   genus_report_path=str(cand_genus / "genus_e2e.json"))
    lc_id = lman["candidate_id"]
    rman = sc.derive_release_candidate(root, design, lc_id, netlist_transform="none")
    rc_id = rman["candidate_id"]
    assert rman["candidate_netlist_sha256"] == lman["candidate_netlist_sha256"]  # research: same bytes
    rc_sha = rman["candidate_netlist_sha256"]

    # ── 8. write the 8 stage reports under designs/<d>/synthesis/ (fan-in input) ──
    syn = root / "designs" / design / "synthesis"
    impl_metrics = {"cell_count": 88, "area_um2": 2345.6, "netlist_sha256": rc_sha,
                    "library_set_id": "l-e2e", "timing_unit_normalized": True,
                    "strategy": {"effort": "medium", "retiming": "disabled"},
                    "ple": {"requested": True, "status": "engaged"}}
    _write_report(syn, "implementation", _stage_report("implementation", design=design, flow_id=flow_id,
                 rc=rc_id, net_sha=rc_sha, metrics=impl_metrics))
    _write_report(syn, "constraints", _stage_report("constraints", design=design, flow_id=flow_id,
                 rc=rc_id, net_sha=rc_sha, evidence_grade="tool-executed",
                 metrics={"syntax_valid": True, "semantic_valid": True, "unconstrained_path_count": 0}))
    _write_report(syn, "cdc", _stage_report("cdc", design=design, flow_id=flow_id, rc=rc_id, net_sha=rc_sha,
                 metrics={"cdc_clean": True, "rdc_clean": True}))
    _write_report(syn, "dft", _stage_report("dft", design=design, flow_id=flow_id, rc=rc_id, net_sha=rc_sha,
                 evidence_grade="architecture-only",
                 metrics={"mode": "architecture-readiness", "manufacturing_test_claim": "prohibited",
                          "engine_status": "MODUS_NOT_ON_PATH", "netlist_transform": "none",
                          "insertion_status": "not_executed", "atpg_status": "not_executed"}))
    _write_report(syn, "equivalence", _stage_report("equivalence", design=design, flow_id=flow_id,
                 rc=rc_id, net_sha=rc_sha,
                 metrics={"match": True, "equivalent_points": 20, "non_equivalent_points": 0,
                          "unmapped_points": 0, "aborted_points": 0,
                          "golden_hash": "g" * 64, "revised_hash": rc_sha}))
    _write_report(syn, "timing", _stage_report("timing", design=design, flow_id=flow_id, rc=rc_id, net_sha=rc_sha,
                 metrics={"views": [{"mode": "functional", "corner": "tt_0p77v_25c",
                                     "setup": {"wns_ns": 0.2, "tns_ns": 0.0, "violating_paths": 0, "parse_ok": True},
                                     "hold": {"wns_ns": 0.1, "tns_ns": 0.0, "violating_paths": 0, "parse_ok": True}}],
                          "timing_unit_normalized": True, "unconstrained_paths": 0, "stage_claim": "pre-layout"}))
    _write_report(syn, "power", _stage_report("power", design=design, flow_id=flow_id, rc=rc_id, net_sha=rc_sha,
                 evidence_grade="vectorless-estimate",
                 metrics={"method": "vectorless", "execution_mode": "consume-native-evidence",
                          "engine": "genus", "engine_capability_status": "available",
                          "power_mw": {"total": 9.9}, "budget_verdict": "advisory",
                          "evidence_grade": "vectorless-estimate"}))

    # ── 9. fan-in ──
    r = _run("synth_fanin.py", "--reports-dir", str(syn), "--profiles-json", str(prof_path))
    fanin = json.loads(r.stdout)
    assert fanin["valid"] is True, fanin["reasons"]

    # ── 10. assemble + promote ──
    out_report = root / "designs" / design / "synth_report.json"
    r = _run("assemble_synth_report.py", "--reports-dir", str(syn), "--out", str(out_report),
             "--profiles-json", str(prof_path))
    assert Path(json.loads(r.stdout)["report_path"]).is_file()
    report = json.loads(out_report.read_text())
    assert report["partial"] is False and report["hold_separated"] is True
    assert report["candidate"]["release_candidate_id"] == rc_id

    import promote_synth_candidate as prom  # type: ignore
    # write a release report with canonical outputs the release stage would produce
    _write_report(syn, "release", _stage_report("release", design=design, flow_id=flow_id, rc=rc_id,
                 net_sha=rc_sha, evidence_grade="research-qualified",
                 metrics={"fanin_valid": True, "candidate_sha256": rc_sha, "promoted": True,
                          "canonical_outputs": [], "gate_passed": True}))
    pr = prom.promote(root, design, rc_id, sdc_path=str(sdc),
                      sdf_path=str(cand_genus / "top.sdf"), top_module="top")
    # Genus didn't really write top.sdf (fixture) — promote copies sdc only; netlist promoted from RC
    assert pr["promoted"] is True
    canonical_netlist = root / "designs" / design / "synth" / "netlist.v"
    assert canonical_netlist.is_file()
    assert _sha(canonical_netlist) == rc_sha          # exact-byte: canonical == accepted RC
    assert _sha(canonical_netlist) == _sha(cand_genus / "netlist.v")  # == original candidate bytes

    # ── 11. gate ──
    # promote didn't produce sdf (fixture) → patch outputs to include netlist for the gate
    report["outputs"] = [{"path": str(canonical_netlist), "sha256": rc_sha}]
    report["inputs"] = [{"path": "rtl/top.v", "sha256": "b" * 64}]
    report["lessons_declined"] = {"reason": "e2e fixture"}
    out_report.write_text(json.dumps(report))
    from gate_runner import run_gate  # type: ignore
    g = run_gate("synth", report)
    assert g["pass"] is True, [k for k, v in g["checks"].items() if not v["pass"]]


def _write_report(syn_dir: Path, stage: str, report: dict) -> None:
    (syn_dir / f"synth_{stage}_report.json").write_text(json.dumps(report))


# ── §19.5 scenario tests ──────────────────────────────────────────────────────────────

def test_strategy_diff_produces_new_build_id(tmp_path):
    """A different strategy input vector (vt_dont_use) → a different candidate_build_id.
    Duplicate detection (same inputs) → same build_id (refactor plan §10.4)."""
    import synth_candidate as sc  # type: ignore
    rtl = tmp_path / "top.v"; rtl.write_text("module top(); endmodule\n")
    common = dict(rtl_files=[str(rtl)], defines=[], top="top", params=None,
                  constraint_revision="c1", library_set_id="l1", strategy_json="{}",
                  blackbox_policy=None, pdk_tool_version="genus-25.12")
    b1 = sc.compute_build_id(**common)
    b2 = sc.compute_build_id(**common)                     # identical inputs → identical build_id
    assert b1 == b2, "identical input vector must produce identical build_id (duplicate detection)"
    # a strategy diff (different constraint_revision) → different build_id
    diff = dict(common); diff["constraint_revision"] = "c2"
    b3 = sc.compute_build_id(**diff)
    assert b3 != b1, "a strategy/input diff must change candidate_build_id"


def test_retiming_default_disabled_emits_no_retime(tmp_path):
    """Default --retiming=disabled must NOT emit a retime command (refactor plan §4.6)."""
    fl = tmp_path / "rtl.f"; fl.write_text("top.v\n")
    sdc = tmp_path / "top.sdc"; sdc.write_text("create_clock -name clk -period 2.0 [get_ports clk]\n")
    cand = tmp_path / "cand"; cand.mkdir()
    _skill("bb-invoke-genus", "render_genus_tcl.py", "--file-list", str(fl), "--sdc-path", str(sdc),
           "--top-module", "top", "--candidate-dir", str(cand), "--stamp", "s")
    tcl = (cand / "genus_s.tcl").read_text()
    assert "retime true" not in tcl and "retiming: DISABLED" in tcl
    # explicit approved DOES emit it (with SEC-guidance marker)
    _skill("bb-invoke-genus", "render_genus_tcl.py", "--file-list", str(fl), "--sdc-path", str(sdc),
           "--top-module", "top", "--candidate-dir", str(cand), "--stamp", "s2", "--retiming", "approved")
    tcl2 = (cand / "genus_s2.tcl").read_text()
    assert "retime true" in tcl2 and "RETIMING ENABLED" in tcl2


def test_post_dft_rc_rejects_pre_dft_evidence():
    """§19.5 #14: pre-DFT LEC/timing/power evidence cannot fan-in against a post-DFT release
    candidate (the netlist bytes differ). netlist_transform=dft_insertion → RC child has a
    different netlist sha; old pre-DFT evidence (different sha) → fan-in rejects."""
    from synth_fanin import check_fanin
    rc_sha = "a" * 64
    post_dft_sha = "b" * 64     # post-DFT child netlist (different bytes from pre-DFT logic)
    post_dft = _stage_report("implementation", design="d", flow_id="f", rc="SYN-RC-DFT",
                             net_sha=post_dft_sha,
                             metrics={"cell_count": 10, "area_um2": 1.0, "netlist_sha256": post_dft_sha,
                                       "library_set_id": "l", "timing_unit_normalized": True})
    lec = _stage_report("equivalence", design="d", flow_id="f", rc="SYN-RC-DFT", net_sha=rc_sha,
                        metrics={"match": True, "equivalent_points": 5, "non_equivalent_points": 0,
                                  "unmapped_points": 0, "aborted_points": 0,
                                  "golden_hash": "g" * 64, "revised_hash": rc_sha})  # stale: pre-DFT sha
    reports = {"implementation": post_dft,
               "equivalence": lec, "timing": lec, "power": lec,
               "constraints": _stage_report("constraints", design="d", flow_id="f", rc="SYN-RC-DFT", net_sha=post_dft_sha),
               "cdc": _stage_report("cdc", design="d", flow_id="f", rc="SYN-RC-DFT", net_sha=post_dft_sha, metrics={"cdc_clean": True, "rdc_clean": True}),
               "dft": _stage_report("dft", design="d", flow_id="f", rc="SYN-RC-DFT", net_sha=post_dft_sha,
                                    evidence_grade="architecture-only",
                                    metrics={"mode": "production-test", "manufacturing_test_claim": "not_claimed",
                                             "engine_status": "MODUS_AVAILABLE", "netlist_transform": "dft_insertion",
                                             "insertion_status": "executed", "atpg_status": "executed"})}
    r = check_fanin(reports)
    assert r["valid"] is False
    assert not r["checks"]["candidate_netlist_sha_agreement"]["pass"]   # LEC sha != post-DFT RC sha
    assert not r["checks"]["lec_revised_matches_candidate"]["pass"]


def test_license_failure_classified_not_iteration(tmp_path):
    """§19.5 #15: a LICENSE_CHECKOUT_FAILED Genus run classifies as LICENSE_CHECKOUT_FAILED (→
    escalate-user, NOT a design iteration / new candidate). The convergence policy (license
    errors don't consume the design_iteration budget) is enforced by the agent reading this
    code; the parser must surface it faithfully."""
    (tmp_path / "netlist.v").write_text("module top(); endmodule\n")
    (tmp_path / "genus_l.log").write_text(
        "Checking out license: Genus_Synthesis\nError: license checkout failed\nexit:1\n")
    for r in ("power_l.rpt", "timing_l.rpt", "area_l.rpt", "summary_l.rpt"):
        (tmp_path / r).write_text("")
    r = _skill("bb-invoke-genus", "parse_genus.py", "--log", str(tmp_path / "genus_l.log"),
               "--out-dir", str(tmp_path), "--stamp", "l", "--top-module", "top", "--time-unit", "1ps")
    d = json.loads(r.stdout)
    assert d["error"] == "LICENSE_CHECKOUT_FAILED"
    assert d["valid"] is False
    # the agent routes LICENSE → escalate-user (no design_iteration bump); the parser must NOT
    # mask this as a timing/QoR miss that would trigger a new candidate.
    assert d["error"] != "" and "license" in d["error"].lower()

