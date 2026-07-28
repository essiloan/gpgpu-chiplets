#!/home/s8/Babel/.venv/bin/python
"""Independent tests for architecture_endpoint_check.py (AC-G8 endpoint gate).

Strategy: build a small SYNTHETIC sealed candidate (real manifest + contract/modules + connection
graph) in a tmp root, so the tests are hermetic and do not touch any real candidate. A CLEAN
baseline must pass; each of the 8 defect modes (+ count-preserving substitution + missing
lifecycle/security edge + undeclared-alias-vs-declared-alias) must be caught. Also asserts the gate
FAILS CLOSED on the real ARCH-C-0008 (no retro-pass) without mutating it.
"""
from __future__ import annotations

import copy
import hashlib
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path("/home/s8/Babel")
SCRIPT = ROOT / ".claude/scripts/architecture_endpoint_check.py"
PY = sys.executable

results = []


def ck(name, ok, detail=""):
    results.append((name, ok, detail))
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}{('  :: ' + detail) if detail and not ok else ''}")


def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


# ---- synthetic candidate builder ----
def build_candidate(tmp: Path, design: str, cid: str, modules: dict, connections: list,
                    aliases_by_mod: "dict | None" = None):
    """Write a minimal sealed candidate: contract/modules/<mid>.json + contract/integration/
    connection_graph.json + manifest.json (with correct per-file sha)."""
    cdir = tmp / "designs" / design / "architecture" / "candidates" / cid
    contract = cdir / "contract"
    (contract / "modules").mkdir(parents=True, exist_ok=True)
    (contract / "integration").mkdir(parents=True, exist_ok=True)
    files = []

    def write(rel, obj):
        p = contract / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        data = (json.dumps(obj, indent=2) + "\n").encode()
        p.write_bytes(data)
        files.append({"path": "contract/" + rel, "sha256": sha(data)})

    for mid, doc in modules.items():
        d = {"module_id": mid, "ports": doc["ports"]}
        if aliases_by_mod and mid in aliases_by_mod:
            d["bundle_aliases"] = aliases_by_mod[mid]
        write(f"modules/{mid}.json", d)
    write("integration/connection_graph.json",
          {"connections": connections, "total_connections": len(connections)})

    manifest = {"architecture_candidate_id": cid, "design": design,
                "candidate_digest": "d-" + sha(cid.encode())[:24], "files": files,
                "file_count": len(files), "immutable": True}
    (cdir / "manifest.json").write_text(json.dumps(manifest, indent=2))
    return cdir


def run_gate(tmp: Path, design: str, cid: str, alias_map: "dict | None" = None):
    cmd = [PY, str(SCRIPT), "--root", str(tmp), "--design", design, "--candidate-id", cid]
    if alias_map is not None:
        amp = tmp / "alias_map.json"
        amp.write_text(json.dumps(alias_map))
        cmd += ["--alias-map", str(amp)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    try:
        rep = json.loads(r.stdout)
    except json.JSONDecodeError:
        rep = {"status": "PARSE_ERROR", "stdout": r.stdout, "stderr": r.stderr}
    return r.returncode, rep


def codes(rep):
    return {f["invariant"] for f in rep.get("findings", [])}


# ---- CLEAN baseline: 2 real scalar edges, correct dir/width/domain, all normative/security wired ----
CLEAN_MODULES = {
    "MA": {"ports": [
        {"name": "data_out", "direction": "output", "width": 8, "domain": "clk_a"},
        {"name": "firewall_enable_o", "direction": "output", "width": 1, "domain": "clk_a"},
        {"name": "lifecycle_state_o", "direction": "output", "width": 2, "domain": "clk_a"}]},
    "MB": {"ports": [
        {"name": "data_in", "direction": "input", "width": 8, "domain": "clk_a"},
        {"name": "firewall_enable_i", "direction": "input", "width": 1, "domain": "clk_a"},
        {"name": "lifecycle_state_i", "direction": "input", "width": 2, "domain": "clk_a"}]},
}
CLEAN_CONNS = [
    {"connection_id": "C1", "source_module": "MA", "source_port": "data_out",
     "dest_module": "MB", "dest_port": "data_in", "width": 8},
    {"connection_id": "C2", "source_module": "MA", "source_port": "firewall_enable_o",
     "dest_module": "MB", "dest_port": "firewall_enable_i", "width": 1},
    {"connection_id": "C3", "source_module": "MA", "source_port": "lifecycle_state_o",
     "dest_module": "MB", "dest_port": "lifecycle_state_i", "width": 2},
]


def main():
    tmp = Path(tempfile.mkdtemp(prefix="epgate_"))

    # baseline clean -> pass
    build_candidate(tmp, "d", "ARCH-C-9001", CLEAN_MODULES, CLEAN_CONNS)
    rc, rep = run_gate(tmp, "d", "ARCH-C-9001")
    ck("baseline_clean_passes", rc == 0 and rep.get("status") == "pass",
       f"rc={rc} status={rep.get('status')} codes={codes(rep)}")

    # M1 MISSING_MODULE
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["dest_module"] = "MZ"
    build_candidate(tmp, "d", "ARCH-C-9002", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9002")
    ck("M1_missing_module", "MISSING_MODULE" in codes(rep))

    # M2 MISSING_PORT
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["dest_port"] = "nonexistent_scalar"
    build_candidate(tmp, "d", "ARCH-C-9003", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9003")
    ck("M2_missing_port", "MISSING_PORT" in codes(rep))

    # M3 UNDECLARED_ALIAS (bundle-looking name, no alias map)
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["source_port"] = "axi4_master"
    c[0]["dest_port"] = "axi4_slave"
    build_candidate(tmp, "d", "ARCH-C-9004", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9004")
    ck("M3_undeclared_alias", "UNDECLARED_ALIAS" in codes(rep))

    # M3b DECLARED alias with exact members -> passes (proves not vacuous)
    mods = copy.deepcopy(CLEAN_MODULES)
    mods["MA"]["ports"] += [{"name": "m_axi_awvalid", "direction": "output", "width": 1, "domain": "clk_a"},
                            {"name": "m_axi_wdata", "direction": "output", "width": 8, "domain": "clk_a"}]
    mods["MB"]["ports"] += [{"name": "s_axi_awvalid", "direction": "input", "width": 1, "domain": "clk_a"},
                            {"name": "s_axi_wdata", "direction": "input", "width": 8, "domain": "clk_a"}]
    c = copy.deepcopy(CLEAN_CONNS)
    c[0] = {"connection_id": "C1", "source_module": "MA", "source_port": "axi4_master",
            "dest_module": "MB", "dest_port": "axi4_slave"}
    build_candidate(tmp, "d", "ARCH-C-9005", mods, c,
                    aliases_by_mod={"MA": {"axi4_master": ["m_axi_awvalid", "m_axi_wdata"]},
                                    "MB": {"axi4_slave": ["s_axi_awvalid", "s_axi_wdata"]}})
    rc, rep = run_gate(tmp, "d", "ARCH-C-9005")
    ck("M3b_declared_alias_passes", rc == 0 and rep.get("status") == "pass",
       f"rc={rc} status={rep.get('status')} codes={codes(rep)}")

    # M3c DECLARED alias but a member is NOT a real port -> UNDECLARED_ALIAS (exact-member map enforced)
    c2 = copy.deepcopy(c)
    build_candidate(tmp, "d", "ARCH-C-9006", mods, c2,
                    aliases_by_mod={"MA": {"axi4_master": ["m_axi_awvalid", "ghost_member"]},
                                    "MB": {"axi4_slave": ["s_axi_awvalid", "s_axi_wdata"]}})
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9006")
    ck("M3c_declared_alias_bad_member_caught", "UNDECLARED_ALIAS" in codes(rep))

    # M4 DIRECTION_MISMATCH (source is an input)
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["source_port"] = "data_in"   # MA has no data_in; use MB as source of its input
    c[0]["source_module"] = "MB"
    build_candidate(tmp, "d", "ARCH-C-9007", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9007")
    ck("M4_direction_mismatch", "DIRECTION_MISMATCH" in codes(rep))

    # M5 WIDTH_MISMATCH
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["width"] = 99
    build_candidate(tmp, "d", "ARCH-C-9008", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9008")
    ck("M5_width_mismatch", "WIDTH_MISMATCH" in codes(rep))

    # M6 DOMAIN_MISMATCH (dest in another domain, no crossing declared)
    mods = copy.deepcopy(CLEAN_MODULES)
    mods["MB"]["ports"][0]["domain"] = "clk_b"
    build_candidate(tmp, "d", "ARCH-C-9009", mods, CLEAN_CONNS)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9009")
    ck("M6_domain_mismatch", "DOMAIN_MISMATCH" in codes(rep))

    # M7 DUPLICATE_DRIVER (two sources into one scalar dest)
    c = copy.deepcopy(CLEAN_CONNS)
    c.append({"connection_id": "C1b", "source_module": "MA", "source_port": "data_out",
              "dest_module": "MB", "dest_port": "data_in", "width": 8})
    build_candidate(tmp, "d", "ARCH-C-9010", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9010")
    ck("M7_duplicate_driver", "DUPLICATE_DRIVER" in codes(rep))

    # M8 UNCONSUMED_NORMATIVE_OUTPUT (add a firewall output with no edge)
    mods = copy.deepcopy(CLEAN_MODULES)
    mods["MA"]["ports"].append({"name": "firewall_aperture_enable", "direction": "output",
                                "width": 6, "domain": "clk_a"})
    build_candidate(tmp, "d", "ARCH-C-9011", mods, CLEAN_CONNS)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9011")
    ck("M8_unconsumed_normative_output", "UNCONSUMED_NORMATIVE_OUTPUT" in codes(rep))

    # M9 missing lifecycle/security edge -> UNDRIVEN_REQUIRED_SECURITY_INPUT
    #    (add a lifecycle_state input on MB with no driving edge; drop C3)
    mods = copy.deepcopy(CLEAN_MODULES)
    mods["MB"]["ports"].append({"name": "lifecycle_state", "direction": "input", "width": 2, "domain": "clk_a"})
    c = [CLEAN_CONNS[0], CLEAN_CONNS[1], CLEAN_CONNS[2]]  # no edge to the new lifecycle_state
    build_candidate(tmp, "d", "ARCH-C-9012", mods, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9012")
    ck("M9_missing_lifecycle_edge", "UNDRIVEN_REQUIRED_SECURITY_INPUT" in codes(rep))

    # M10 count-preserving endpoint substitution: swap a valid dest for another VALID input port of
    # the SAME module (count of edges/endpoints preserved), but width now mismatches -> caught.
    # Proves the gate is endpoint conservation, not count conservation.
    c = copy.deepcopy(CLEAN_CONNS)
    c[0]["dest_port"] = "firewall_enable_i"   # exists (input) but width 1 vs edge width 8
    build_candidate(tmp, "d", "ARCH-C-9013", CLEAN_MODULES, c)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9013")
    # both a duplicate-safe substitution AND width mismatch; the key assertion is it does NOT pass
    ck("M10_count_preserving_substitution_caught",
       rep.get("status") != "pass" and "WIDTH_MISMATCH" in codes(rep))

    # M11b arbitrated fan-in: two first-fault sources into one leg (protocol=first-fault) is LEGAL
    # (no DUPLICATE_DRIVER); but two NON-arbitrated sources into one scalar dest is still caught.
    mods = copy.deepcopy(CLEAN_MODULES)
    mods["MA"]["ports"].append({"name": "ff_o", "direction": "output", "width": 168, "domain": "clk_a"})
    mods["MB"]["ports"].append({"name": "ff_leg", "direction": "input", "width": 168, "domain": "clk_a"})
    # a 2nd producer module MC
    mods["MC"] = {"ports": [{"name": "ff_o", "direction": "output", "width": 168, "domain": "clk_a"}]}
    arb = copy.deepcopy(CLEAN_CONNS)
    arb.append({"connection_id": "FF1", "source_module": "MA", "source_port": "ff_o",
                "dest_module": "MB", "dest_port": "ff_leg", "width": 168, "protocol": "first-fault"})
    arb.append({"connection_id": "FF2", "source_module": "MC", "source_port": "ff_o",
                "dest_module": "MB", "dest_port": "ff_leg", "width": 168, "protocol": "first-fault"})
    build_candidate(tmp, "d", "ARCH-C-9015", mods, arb)
    rc, rep = run_gate(tmp, "d", "ARCH-C-9015")
    ck("M11b_arbitrated_fanin_no_dupdriver",
       rc == 0 and "DUPLICATE_DRIVER" not in codes(rep), f"codes={codes(rep)}")
    # same two edges WITHOUT the arbitrated protocol -> DUPLICATE_DRIVER caught
    arb2 = copy.deepcopy(arb)
    arb2[-1]["protocol"] = "status"
    arb2[-2]["protocol"] = "status"
    build_candidate(tmp, "d", "ARCH-C-9016", mods, arb2)
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9016")
    ck("M11c_nonarbitrated_double_drive_caught", "DUPLICATE_DRIVER" in codes(rep))

    # M11 integrity: tamper a sealed byte after sealing -> tool_error (fail-closed, no validate)
    cdir = build_candidate(tmp, "d", "ARCH-C-9014", CLEAN_MODULES, CLEAN_CONNS)
    tampered = cdir / "contract/modules/MA.json"
    tampered.write_text(tampered.read_text() + "\n// tamper")
    _rc, rep = run_gate(tmp, "d", "ARCH-C-9014")
    ck("M11_tamper_fails_closed", rep.get("status") == "tool_error"
       and "INTEGRITY" in str(rep.get("error", "")))

    # REAL ARCH-C-0008 must FAIL CLOSED (no retro-pass) — read-only, no mutation
    rc, rep = run_gate(ROOT, "gpgpu_chiplets", "ARCH-C-0008")
    ck("real_ARCH-C-0008_fails_closed", rc != 0 and rep.get("status") == "fail"
       and rep.get("endpoint_summary", {}).get("critical", 0) > 0,
       f"rc={rc} status={rep.get('status')}")

    passed = sum(1 for _n, ok, _d in results if ok)
    print(f"\n{passed}/{len(results)} endpoint-gate tests PASS")
    failed = [n for n, ok, _d in results if not ok]
    if failed:
        print("FAILED:", ", ".join(failed))
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
