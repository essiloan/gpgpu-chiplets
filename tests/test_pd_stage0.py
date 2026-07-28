#!/home/s8/Babel/.venv/bin/python
"""Stage-0 exit-gate tests for the bba-guru-pd multi-subagent refactor.

Codifies the plan's Stage-0 exit criteria (§16.1/§17): action-aware Innovus parser, profile
rendering, QRC dedup, candidate promotion + tamper rejection, capability probe (incl. the
/usr/sbin/pvs negative fixture), schema fixtures, dependency-aware fan-in, evidence-grade
aggregation, atomic flow-state + journal recovery. No live EDA — all deterministic fixtures.

Run: $BB_CAD_PYTHON -m pytest tests/test_pd_stage0.py -v
"""
from __future__ import annotations
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / ".claude" / "scripts"
sys.path.insert(0, str(SCRIPTS))
PY = sys.executable
ROOT_STR = str(ROOT)


def _run(script: str, *args: str, **kw) -> subprocess.CompletedProcess:
    env = dict(os.environ)
    env.update(kw.pop("env", {}))
    return subprocess.run([PY, str(SCRIPTS / script), *args], capture_output=True, text=True, env=env)


# ── 1. Innovus action-aware parser (the P0 §4.2 fix) + profile rendering ──────────────

def _innovus_render(out_dir: Path, profile: str | None = None, action: str | None = None,
                    restore: str | None = None) -> str:
    args = ["--netlist", str(out_dir / "top.v"), "--sdc", str(out_dir / "top.sdc"),
            "--top-module", "top", "--design-name", "demo", "--out-dir", str(out_dir),
            "--gds-dir", str(out_dir), "--stamp", "s", "--corners", "tt_0p77v_25c"]
    if profile:
        args += ["--profile", profile]
    elif action:
        args += ["--action", action]
    if restore:
        args += ["--restore-design", restore]
    r = subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-innovus/scripts/render_innovus_tcl.py"),
                        *args], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    return (out_dir / "innovus_s.tcl").read_text()


def test_innovus_floorplan_profile_no_streamout(tmp_path):
    (tmp_path / "top.v").write_text("module top(); endmodule")
    (tmp_path / "top.sdc").write_text("create_clock -name clk -period 1400 [get_ports clk]")
    tcl = _innovus_render(tmp_path, profile="floorplan")
    assert "saveDesign" in tcl and "floorplan -core_margin" in tcl
    # No streamOut COMMAND (comment mentions are fine; a bare `streamOut <gds>` line is not)
    assert not any(ln.lstrip().startswith("streamOut ") for ln in tcl.splitlines())


def test_innovus_legacy_full_byte_compat(tmp_path):
    (tmp_path / "top.v").write_text("module top(); endmodule")
    (tmp_path / "top.sdc").write_text("create_clock -name clk -period 1400 [get_ports clk]")
    tcl = _innovus_render(tmp_path, profile="legacy_full")
    for cmd in ("defOut ", "saveDesign ", "streamOut "):
        assert any(ln.lstrip().startswith(cmd) for ln in tcl.splitlines()), f"legacy_full missing {cmd!r}"


def test_innovus_parser_action_aware(tmp_path):
    """floorplan run (exit 0 + .enc, no GDS) is VALID — was invalid before the P0 fix."""
    (tmp_path / "demo.enc").mkdir()
    (tmp_path / "fp.log").write_text("exit:0\n")
    r = subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-innovus/scripts/parse_innovus.py"),
                        "--log", str(tmp_path / "fp.log"), "--out-dir", str(tmp_path),
                        "--gds-dir", str(tmp_path), "--stamp", "s", "--design-name", "demo",
                        "--action", "init,floorplan,save_checkpoint"], capture_output=True, text=True)
    d = json.loads(r.stdout)
    assert d["valid"] is True, "floorplan subset must be valid without a GDS"

    # release_candidate: def + gds present → valid
    (tmp_path / "demo.def").write_text("x")
    (tmp_path / "demo.gds").write_text("GDS")
    r = subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-innovus/scripts/parse_innovus.py"),
                        "--log", str(tmp_path / "fp.log"), "--out-dir", str(tmp_path),
                        "--gds-dir", str(tmp_path), "--stamp", "s2", "--design-name", "demo",
                        "--action", "restore,defout,streamout"], capture_output=True, text=True)
    assert json.loads(r.stdout)["valid"] is True

    # legacy missing GDS → invalid with a precise action-scoped reason
    (tmp_path / "demo.gds").unlink()
    r = subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-innovus/scripts/parse_innovus.py"),
                        "--log", str(tmp_path / "fp.log"), "--out-dir", str(tmp_path),
                        "--gds-dir", str(tmp_path), "--stamp", "s3", "--design-name", "demo",
                        "--action", "defout,save_checkpoint,streamout"], capture_output=True, text=True)
    d = json.loads(r.stdout)
    assert d["valid"] is False and "streamout" in d["error"]


# ── 2. QRC dedup: shared typ03 techfile → one parasitic_set_id ───────────────────────

def test_quantus_parasitic_set_id_dedup(tmp_path):
    qrc = tmp_path / "qrc.tech"
    qrc.write_text("typ03")
    (tmp_path / "top_tt.spef").write_text("SPEF " * 300)  # >1KB so valid
    (tmp_path / "qrc_s.log").write_text("exit:0\n")
    run = lambda corner: subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-quantus/scripts/parse_quantus.py"),
        "--log", str(tmp_path / "qrc_s.log"), "--out-dir", str(tmp_path), "--stamp", "s",
        "--top-module", "top", "--corner", corner, "--qrc-tech-file", str(qrc)],
        capture_output=True, text=True)
    ids = {json.loads(run(c).stdout)["parasitic_set_id"] for c in ("tt_0p77v_25c", "ss_0p72v_100c")}
    assert len(ids) == 1, "corners sharing one QRC techfile hash must share ONE parasitic_set_id"
    # distinct QRC techfile → distinct id
    qrc2 = tmp_path / "qrc2.tech"; qrc2.write_text("typ05")
    (tmp_path / "top_ff.spef").write_text("SPEF " * 300)
    r2 = subprocess.run([PY, str(ROOT / ".claude/skills/bb-invoke-quantus/scripts/parse_quantus.py"),
        "--log", str(tmp_path / "qrc_s.log"), "--out-dir", str(tmp_path), "--stamp", "s",
        "--top-module", "top", "--corner", "ff_0p88v_m40c", "--qrc-tech-file", str(qrc2)],
        capture_output=True, text=True)
    assert json.loads(r2.stdout)["parasitic_set_id"] not in ids


# ── 3. Candidate export → exact-byte promotion → tamper rejection ────────────────────

def test_release_exact_byte_promotion_and_tamper(tmp_path):
    gds = tmp_path / "src.gds"; gds.write_bytes(b"FAKE_GDS_v1")
    (tmp_path / "m.map").write_text("map")
    (tmp_path / "so.tcl").write_text("script")
    design_dir = tmp_path  # promote uses <root>/designs/<design>/gdsii; fake it with --root tmp/designs-root
    root = tmp_path / "r"
    ckpt = "a" * 64
    r = _run("promote_pd_release.py", "--root", str(root), "--design", "demo", "export",
             "--gds-path", str(gds), "--streamout-map", str(tmp_path / "m.map"),
             "--streamout-script", str(tmp_path / "so.tcl"), "--tool-version", "innovus-25.12",
             "--physical-checkpoint-sha", ckpt)
    cid = json.loads(r.stdout)["candidate_id"]
    # promote → exact-byte match
    r = _run("promote_pd_release.py", "--root", str(root), "--design", "demo", "promote",
             "--candidate-id", cid, "--release-id", "r1")
    assert json.loads(r.stdout)["promoted"] is True
    # tamper candidate → reject
    (root / "designs/demo/gdsii/candidates" / cid / "demo.gds").write_bytes(b"TAMPERED")
    r = _run("promote_pd_release.py", "--root", str(root), "--design", "demo", "promote",
             "--candidate-id", cid, "--release-id", "r2")
    d = json.loads(r.stdout)
    assert d["promoted"] is False and d["reason"] == "CANDIDATE_TAMPERED"


# ── 4. Capability probe: pvs negative fixture + qrc dedup count ───────────────────────

def test_capability_probe_pvs_collision_and_qrc():
    r = _run("probe_pd_capabilities.py", "--root", ROOT_STR, "--out", "/tmp/_cap_test.json")
    d = json.loads(r.stdout)
    assert d["eda"]["innovus"]["available"] is True
    assert d["eda"]["pvs"]["available"] is False
    assert d["eda"]["pvs"]["reason"] == "VENDOR_SIGNATURE_MISMATCH"   # /usr/sbin/pvs is LVM
    for t in ("tempus", "voltus", "pegasus", "quantus"):
        assert d["eda"][t]["reason"] == "BINARY_NOT_FOUND"
    assert d["pdk"]["qrc_unique_techfiles"] == 1                      # typ03 shared by SS/TT/FF
    assert d["claude_code"]["nested_agents"] is True
    assert d["claude_code"]["subagent_model_inherit_precedence"] is False  # 2.1.195 < 2.1.196


# ── 5. Schema fixtures: stage envelope + per-stage provenance ────────────────────────

def test_stage_schema_validation_via_aggregator(tmp_path):
    from aggregate_pd_report import validate_stage_report
    good = {"artifact_type": "pd_extraction_report", "design_name": "x", "flow_id": "f",
            "stage": "extraction", "status": "passed", "evidence_grade": "research_closure",
            "physical_revision": 3, "physical_checkpoint": {"path": "p.enc", "sha256": "0" * 64},
            "engine": {"requested": "quantus", "actual": "innovus_extractRC"},
            "provenance": {"parasitic_set_id": "rc-1", "logic_netlist_id": None,
                           "constraint_set_id": None, "analysis_view_set_id": None,
                           "activity_set_id": None, "deck_set_id": None, "release_candidate_id": None},
            "attempt": {"stage_attempt": 1, "physical_iteration": 3}}
    p = tmp_path / "pd_extraction_report.json"
    p.write_text(json.dumps(good))
    assert validate_stage_report(p)["valid"] is True
    # required provenance key parasitic_set_id OMITTED → invalid (the schema enforces presence;
    # null-vs-non-null consistency is then enforced by validate_pd_fanin at release time)
    bad = dict(good)
    bad_prov = {k: v for k, v in good["provenance"].items() if k != "parasitic_set_id"}
    bad["provenance"] = bad_prov
    p2 = tmp_path / "bad.json"; p2.write_text(json.dumps(bad))
    assert validate_stage_report(p2)["valid"] is False


# ── 6. Fan-in: mixed revision rejected, parasitic drift rejected, clean accepted ─────

def _envelope(stage, **kw):
    base = {"artifact_type": f"pd_{stage}_report", "design_name": "x", "flow_id": "f",
            "stage": stage, "status": "passed", "evidence_grade": "research_closure",
            "physical_revision": 3,
            "physical_checkpoint": {"path": "p.enc", "sha256": "0" * 64},
            "engine": {"requested": "x", "actual": "x"},
            "provenance": {"logic_netlist_id": None, "constraint_set_id": None,
                           "analysis_view_set_id": None, "parasitic_set_id": None,
                           "activity_set_id": None, "deck_set_id": None, "release_candidate_id": None},
            "attempt": {"stage_attempt": 1, "physical_iteration": 3}}
    base.update(kw)
    return base


def test_fanin_clean_and_drift():
    from validate_pd_fanin import check_fanin
    reports = {
        "floorplan": _envelope("floorplan"),
        "implementation": _envelope("implementation",
                                    metrics={"postroute_netlist_hash": "h" * 64}),
        "extraction": _envelope("extraction", provenance={"parasitic_set_id": "rc-1"}),
        "timing": _envelope("timing",
                            provenance={"parasitic_set_id": "rc-1", "constraint_set_id": "s", "analysis_view_set_id": "v"}),
        "power": _envelope("power", provenance={"parasitic_set_id": "rc-1", "activity_set_id": "a"}),
        "physverify": _envelope("physverify", provenance={"deck_set_id": "d"}),
        "lec": _envelope("lec", metrics={"revised_netlist_hash": "h" * 64}),
        "release": _envelope("release", provenance={"release_candidate_id": "c"},
                             metrics={"candidate_sha256": "g" * 64, "promoted_release_sha256": "g" * 64}),
    }
    assert check_fanin(reports)["valid"] is True
    # mixed physical_revision → rejected
    bad = dict(reports); bad["timing"] = dict(reports["timing"]); bad["timing"]["physical_revision"] = 2
    assert check_fanin(bad)["valid"] is False
    # parasitic drift (timing uses a different set than extraction) → rejected
    bad2 = dict(reports); t = dict(reports["timing"]); t["provenance"] = dict(t["provenance"]); t["provenance"]["parasitic_set_id"] = "rc-OTHER"
    bad2["timing"] = t
    assert check_fanin(bad2)["valid"] is False
    # LEC revised hash != implementation postroute hash → rejected
    bad3 = dict(reports); l = dict(reports["lec"]); l["metrics"] = {"revised_netlist_hash": "z" * 64}
    bad3["lec"] = l
    assert check_fanin(bad3)["valid"] is False


# ── 7. Evidence-grade aggregation = MIN over required domains ────────────────────────

def test_evidence_grade_aggregation_min():
    from aggregate_pd_report import min_grade
    reports = {d: {"evidence_grade": g} for d, g in
               [("timing", "research_closure"), ("power", "research_closure"),
                ("physverify", "in_design"), ("lec", "research_closure"), ("release", "research_closure")]}
    overall, per = min_grade(reports)
    assert overall == "in_design", "overall is the MIN, dragged down by in_design physverify"
    assert per["physverify"] == "in_design"


# ── 8. Atomic flow-state + journal recovery ──────────────────────────────────────────

def test_flow_state_atomic_and_journal_rebuild(tmp_path):
    from pd_flow_state import empty_state, set_stage, bump_physical_revision, save, state_path_for
    import pd_event_journal as jrn
    sp = state_path_for(tmp_path, "demo")
    state = empty_state("pd-demo", "demo")
    set_stage(state, "floorplan", "passed", revision=1)
    set_stage(state, "implementation", "passed", physical_revision=1)
    save(sp, state)
    assert json.loads(Path(sp).read_text())["active_physical_revision"] == 0
    # bump → read-only closure stages marked stale
    state2 = json.loads(Path(sp).read_text())
    # accept the implementation at P1, then bump
    set_stage(state2, "extraction", "passed", physical_revision=1)
    set_stage(state2, "timing", "passed", physical_revision=1)
    bump_physical_revision(state2, "ECO")
    save(sp, state2)
    s3 = json.loads(Path(sp).read_text())
    assert s3["active_physical_revision"] == 1
    assert s3["stages"]["extraction"]["status"] == "stale"
    # journal append + replay + rebuild
    ev = tmp_path / "events.jsonl"
    jrn.append(ev, "pd-demo", "STAGE_ACCEPTED", stage="implementation", physical_revision=1)
    jrn.append(ev, "pd-demo", "STAGE_STALE", stage="extraction", physical_revision=1, reason="ECO")
    replayed = jrn.replay(ev)
    assert len(replayed) == 2 and replayed[1]["prev_hash"] is not None
    snap = jrn.rebuild_state_snapshot(ev)
    assert snap["stages"]["extraction"]["status"] == "stale"


# ── 9. Gate hardening: lec_match canonical + em_evidence_status ban ──────────────────

def test_pd_gate_lec_canonical_and_em_evidence():
    sys.path.insert(0, str(ROOT / ".claude/skills/_gate_common"))
    from gate_runner import run_gate
    base = {"design_name": "x", "drc_violations": 0, "lec_match": True, "lvs_match": True,
            "timing_corners": [{"corner": "tt", "wns_ns": 0.1, "timing_met": True}],
            "gds_path": "x.gds", "physverify_ok": True, "ir_drop_mv": 12.0, "em_violations": 0,
            "power_mw": {"total": 10}, "em_evidence_status": "parsed",
            "evidence_grade": "research_closure", "lessons_declined": {"reason": "fixture"}}
    assert run_gate("pd", dict(base))["pass"] is True
    # lec_match=False (lvs_match still True) → gate must fail (canonical key)
    bad = dict(base); bad["lec_match"] = False
    assert run_gate("pd", bad)["pass"] is False
    # em_evidence_status=unparsed with em_violations==0 → em_clean must fail (missing-as-0 ban)
    bad2 = dict(base); bad2["em_evidence_status"] = "unparsed"
    assert run_gate("pd", bad2)["checks"]["em_clean"]["pass"] is False


# ── 10. PD profile axes (validate_pd_profile) — toolchain-driven gating ──────────────

def test_pd_profile_research_baseline_and_foundry_block():
    from validate_pd_profile import validate_profile, default_profiles
    assert validate_profile(default_profiles())["valid"] is True
    # rail-static claiming closure → fail
    p = default_profiles(); assert not validate_profile(p, {"power_closed": True})["valid"]
    # in-design claiming foundry_deck_used → fail
    assert not validate_profile(default_profiles(), {"foundry_deck_used": True})["valid"]
    # foundry-signoff release_claim → CAPABILITY_BLOCKED (no standalone Pegasus/Tempus/Voltus)
    p = default_profiles(); p["release_claim"] = "foundry-signoff"; p["physverify"] = "foundry-deck"
    assert not validate_profile(p, {"engine_status": "PEGASUS_ABSENT", "capability": {}})["valid"]


# ── 11. PD candidate lineage (pd_candidate) + tamper rejection ───────────────────────

def test_pd_candidate_lineage_and_tamper(tmp_path):
    root = tmp_path / "r"
    r = _run("pd_candidate.py", "--root", str(root), "--design", "demo", "seal-floorplan",
             "--build-id", "b-1", "--checkpoint-path", "fp.enc", "--checkpoint-sha256", "a" * 64)
    fc = json.loads(r.stdout)["candidate_id"]            # PD-FC-0001
    assert fc.startswith("PD-FC-")
    r = _run("pd_candidate.py", "--root", str(root), "--design", "demo", "seal-physical",
             "--parent-floorplan-candidate-id", fc, "--build-id", "b-2", "--physical-revision", "1",
             "--checkpoint-path", "phys.enc", "--checkpoint-sha256", "b" * 64, "--postroute-netlist-sha256", "c" * 64)
    pc = json.loads(r.stdout)["candidate_id"]            # PD-PC-0001
    assert pc.startswith("PD-PC-") and json.loads(r.stdout)["parent_floorplan_candidate_id"] == fc
    r = _run("pd_candidate.py", "--root", str(root), "--design", "demo", "derive-release",
             "--parent-physical-candidate-id", pc, "--gds-candidate-sha256", "d" * 64)
    rc = json.loads(r.stdout)["candidate_id"]            # PD-R-0001
    assert rc.startswith("PD-R-") and json.loads(r.stdout)["parent_physical_candidate_id"] == pc
    # verify recorded = immutable; tamper = rejected
    assert json.loads(_run("pd_candidate.py", "--root", str(root), "--design", "demo",
                           "verify", "--candidate-id", pc).stdout)["immutable"] is True
    v = _run("pd_candidate.py", "--root", str(root), "--design", "demo",
             "verify", "--candidate-id", pc, "--actual-sha", "X" * 64)
    assert v.returncode == 1 and json.loads(v.stdout)["reason"] == "CANDIDATE_TAMPERED"
    # unknown parent rejected
    bad = _run("pd_candidate.py", "--root", str(root), "--design", "demo", "seal-physical",
               "--parent-floorplan-candidate-id", "PD-FC-9999", "--build-id", "b",
               "--physical-revision", "9", "--checkpoint-path", "x", "--checkpoint-sha256", "e" * 64)
    assert bad.returncode != 0

