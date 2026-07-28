#!/home/s8/Babel/.venv/bin/python
"""test_arch_h2_topology.py — ARCH-H2 coordinator + worker split + hooks fixture.

Pins the bba-architect refactor Phase H2 (plan §26.2): the monolith is replaced by a no-Write
coordinator + 8 bba-arch-* workers, guarded by 5 enforcement hooks, driving the H1 spine. This is
a MAIN()-RUNNER test (not pytest — the harness convention, see test_arch_h1_spine.py): run it as
`$BB_CAD_PYTHON .claude/tests/test_arch_h2_topology.py`.

It asserts the STRUCTURE + that the enforcement actually FIRES (negative cases), not just presence:
  A. agent topology — coordinator has no Write/Edit + has Agent; each worker declares depth-1
     (never spawns), the read-only workers have no Write/Edit, the review worker has no Bash;
  B. hook wiring — the 5 architect hooks are registered on the right events;
  C. spawn allowlist — bba-arch-* worker ALLOWED, a non-arch spawn IGNORED, a bogus bba-arch-x BLOCKED;
  D. write-scope — dormant with no flow state; once live, compat REFUSED / worker-area ALLOWED /
     script-owned REFUSED / package-grant ALLOWED / ungranted REFUSED;
  E. bash-runner — an approved architecture_*.py ALLOWED, a hand-mutation of architecture/ BLOCKED,
     an unrelated command IGNORED;
  F. stage-artifact-check — a valid envelope report PASSES, a bad-enum report is REJECTED.
Every guard must fire exactly as expected; any drift is a non-zero exit.
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AGENTS = ROOT / ".claude" / "agents"
HOOKS = ROOT / ".claude" / "hooks"
SETTINGS = ROOT / ".claude" / "settings.json"
WORKGRAPH = ROOT / ".claude" / "scripts" / "architecture_workgraph.py"
PYTHON = "/home/s8/Babel/.venv/bin/python"

WORKERS = [
    "bba-arch-contract", "bba-arch-prd", "bba-arch-system", "bba-arch-module",
    "bba-arch-integrator", "bba-arch-static", "bba-arch-review", "bba-arch-release",
]

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, ok, detail))


def _frontmatter(path: Path) -> "tuple[dict, str]":
    """Return (frontmatter-as-dict-of-raw-lines, body). Minimal YAML: we only need name/tools."""
    text = path.read_text()
    m = re.match(r"^---\n(.*?)\n---\n(.*)$", text, re.S)
    if not m:
        return {}, text
    fm_raw, body = m.group(1), m.group(2)
    fm: "dict[str, str]" = {}
    for line in fm_raw.splitlines():
        mm = re.match(r"^([A-Za-z0-9_-]+):\s*(.*)$", line)
        if mm:
            fm[mm.group(1)] = mm.group(2).strip()
    return fm, body


def _tools_list(fm: dict) -> "list[str]":
    raw = fm.get("tools", "")
    return re.findall(r"[A-Za-z]+", raw)


def _run(args: "list[str]", stdin: str, env_extra: "dict | None" = None) -> "tuple[int, str]":
    env = dict(os.environ)
    env["CLAUDE_PROJECT_DIR"] = str(ROOT)
    env["BB_CAD_PYTHON"] = PYTHON
    if env_extra:
        env.update(env_extra)
    p = subprocess.run(args, input=stdin, capture_output=True, text=True, env=env, cwd=str(ROOT))
    return p.returncode, (p.stdout + p.stderr)


# ---------------------------------------------------------------------------
# A. agent topology
# ---------------------------------------------------------------------------
def test_topology() -> None:
    # coordinator exists, no Write/Edit, has Agent + Bash
    coord = AGENTS / "bba-architect.md"
    check("topology.coordinator_exists", coord.is_file())
    fm, body = _frontmatter(coord)
    tools = _tools_list(fm)
    check("topology.coordinator_no_write", "Write" not in tools and "Edit" not in tools, str(tools))
    check("topology.coordinator_has_agent", "Agent" in tools, str(tools))
    check("topology.coordinator_has_bash", "Bash" in tools, str(tools))
    check("topology.coordinator_name_stem", fm.get("name") == "bba-architect", fm.get("name", ""))

    # all 8 workers exist with matching name stem
    for w in WORKERS:
        p = AGENTS / f"{w}.md"
        check(f"topology.{w}.exists", p.is_file())
        if not p.is_file():
            continue
        fm, body = _frontmatter(p)
        check(f"topology.{w}.name_stem", fm.get("name") == w, fm.get("name", ""))
        # depth-1: worker must NOT carry the Agent tool, and must state it never spawns a child
        wtools = _tools_list(fm)
        check(f"topology.{w}.no_agent_tool", "Agent" not in wtools, str(wtools))
        check(f"topology.{w}.declares_depth1",
              "never spawns a child" in body or "never spawns another agent" in body
              or "NO_CHILD_SPAWN" in body)

    # read-only workers must have no Write/Edit
    for w in ("bba-arch-contract", "bba-arch-static", "bba-arch-review"):
        fm, _ = _frontmatter(AGENTS / f"{w}.md")
        t = _tools_list(fm)
        check(f"topology.{w}.read_only", "Write" not in t and "Edit" not in t, str(t))
    # review worker additionally has no Bash (pure read-only evaluator)
    fm, _ = _frontmatter(AGENTS / "bba-arch-review.md")
    check("topology.review.no_bash", "Bash" not in _tools_list(fm), str(_tools_list(fm)))
    # authoring workers DO have Write
    for w in ("bba-arch-prd", "bba-arch-system", "bba-arch-module", "bba-arch-integrator"):
        fm, _ = _frontmatter(AGENTS / f"{w}.md")
        check(f"topology.{w}.can_write", "Write" in _tools_list(fm), str(_tools_list(fm)))


# ---------------------------------------------------------------------------
# B. hook wiring
# ---------------------------------------------------------------------------
def test_hook_wiring() -> None:
    settings = json.loads(SETTINGS.read_text())
    hooks = settings.get("hooks", {})

    def cmds_for(event: str) -> str:
        blob = json.dumps(hooks.get(event, []))
        return blob

    wanted = {
        "PreToolUse": ["bb-hook-architect-bash-runner-policy.sh",
                       "bb-hook-architect-write-scope.sh",
                       "bb-hook-architect-agent-allowlist.sh"],
        "PostToolUse": ["bb-hook-architect-stage-artifact-check.sh"],
        "SubagentStop": ["bb-hook-architect-subagent-stop.sh"],
    }
    for event, names in wanted.items():
        blob = cmds_for(event)
        for n in names:
            check(f"hooks.{n}.wired_on_{event}", n in blob)
    # every architect hook file exists + is executable
    for hookname in [x for lst in wanted.values() for x in lst]:
        p = HOOKS / hookname
        check(f"hooks.{hookname}.exists_exec", p.is_file() and os.access(p, os.X_OK))


# ---------------------------------------------------------------------------
# C. spawn allowlist hook fires
# ---------------------------------------------------------------------------
def test_spawn_allowlist() -> None:
    hook = str(HOOKS / "bb-hook-architect-agent-allowlist.sh")

    def spawn(subtype: str) -> int:
        payload = json.dumps({"tool_name": "Agent", "tool_input": {"subagent_type": subtype}})
        rc, _ = _run(["bash", hook], payload)
        return rc

    check("spawn.approved_worker_allowed", spawn("bba-arch-module") == 0)
    check("spawn.non_arch_ignored", spawn("Explore") == 0)          # not our family → pass through
    check("spawn.other_domain_ignored", spawn("bba-rtl-implementer") == 0)
    check("spawn.bogus_arch_blocked", spawn("bba-arch-hacker") == 2)  # in family, not allowlisted


# ---------------------------------------------------------------------------
# D. write-scope authority (via architecture_workgraph.py check-write, exercised in a tmp root)
# ---------------------------------------------------------------------------
def test_write_scope() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h2_ws_"))
    design = "demo"
    arch = tmp / "designs" / design / "architecture"
    (arch / "work_packages").mkdir(parents=True)

    def cw(target: str) -> "tuple[bool, str]":
        rc, out = _run([PYTHON, str(WORKGRAPH), "--root", str(tmp), "--design", design,
                        "check-write", target], "")
        try:
            d = json.loads(out)
            return d.get("writable"), d.get("class", "")
        except json.JSONDecodeError:
            return None, out[:80]

    # 1. dormant before the flow is live (no state file) → everything writable
    w, cls = cw(f"designs/{design}/PRD.md")
    check("write_scope.dormant_before_init", w is True and cls == "LEGACY_FLOW", f"{w}/{cls}")

    # activate the flow
    (arch / "architecture_flow_state.json").write_text('{"artifact_type":"architecture_flow_state"}')
    # seed a package granting one module write-set
    pkg = {"package_id": "WP-M01", "design_name": design, "scope": "m01",
           "allowed_write_paths": ["architecture/contracts/modules/M01"],
           "read_only_deps": [], "acceptance_checks": [],
           "output_schemas": ["architecture_module_contract.schema.json"], "depends_on": []}
    (arch / "work_packages" / "WP-M01.json").write_text(json.dumps(pkg))

    cases = {
        f"designs/{design}/PRD.md": (False, "COMPAT_PATH"),
        f"designs/{design}/mas/mas.json": (False, "COMPAT_PATH"),
        f"designs/{design}/arch_spec/ID/x.yaml": (False, "COMPAT_PATH"),
        f"designs/{design}/architecture/architecture_flow_state.json": (False, "SCRIPT_OWNED"),
        f"designs/{design}/architecture/work_packages/WP-M01.json": (False, "SCRIPT_OWNED"),
        f"designs/{design}/architecture/generated/module_tree.md": (True, "WORKER_AREA"),
        f"designs/{design}/architecture/reports/architecture_prd_report.json": (True, "WORKER_AREA"),
        f"designs/{design}/architecture/contracts/modules/M01/M01.yaml": (True, "WORKER_AREA"),
        f"designs/{design}/architecture/random_thing.json": (False, "UNGRANTED"),
    }
    for target, (exp_w, exp_c) in cases.items():
        w, cls = cw(target)
        tag = target.split("/architecture/")[-1] if "/architecture/" in target else target.split(f"{design}/")[-1]
        check(f"write_scope.live.{tag}", w == exp_w and cls == exp_c, f"got {w}/{cls} want {exp_w}/{exp_c}")

    # move tmp aside (harness bans rm; leave it under /tmp)
    try:
        os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))
    except OSError:
        pass


# ---------------------------------------------------------------------------
# E. bash-runner-policy hook fires
# ---------------------------------------------------------------------------
def test_bash_runner() -> None:
    hook = str(HOOKS / "bb-hook-architect-bash-runner-policy.sh")

    def run_cmd(command: str) -> int:
        payload = json.dumps({"tool_name": "Bash", "tool_input": {"command": command}})
        rc, _ = _run(["bash", hook], payload)
        return rc

    check("bash.approved_script_allowed",
          run_cmd("$BB_CAD_PYTHON .claude/scripts/architecture_state.py --root . --design d init") == 0)
    check("bash.unrelated_ignored", run_cmd("git status && ls designs") == 0)
    check("bash.other_domain_ignored",
          run_cmd("$BB_CAD_PYTHON .claude/scripts/rtl_state.py --design d init") == 0)
    check("bash.hand_mutation_blocked",
          run_cmd("echo x > designs/demo/architecture/authority_registry.yaml") == 2)
    check("bash.hand_edit_compat_blocked",
          run_cmd("sed -i s/a/b/ designs/demo/mas/mas.json") == 2)


# ---------------------------------------------------------------------------
# F. stage-artifact-check hook fires (PostToolUse envelope validation)
# ---------------------------------------------------------------------------
def test_stage_artifact_check() -> None:
    hook = str(HOOKS / "bb-hook-architect-stage-artifact-check.sh")
    tmp = Path(tempfile.mkdtemp(prefix="arch_h2_sar_"))

    good = {
        "artifact_type": "architecture_prd_report", "design_name": "demo",
        "flow_id": "ARCH-demo-1", "stage": "prd", "worker": "bba-arch-prd",
        "status": "pass", "evidence_grade": "parsed-structural",
        "started_at": "2026-07-14T00:00:00Z", "ended_at": "2026-07-14T00:01:00Z",
        # stage-specific extra keys are legal (H5/H6); the hook validates the envelope projection
        "requirements_count": 12,
    }
    bad = dict(good)
    bad["status"] = "green"      # not in the envelope enum → must be rejected

    def fire(report: dict) -> int:
        f = tmp / "architecture_prd_report.json"
        f.write_text(json.dumps(report))
        payload = json.dumps({"tool_name": "Write", "tool_input": {"file_path": str(f)}})
        rc, _ = _run(["bash", hook], payload)
        return rc

    check("stage_artifact.valid_envelope_passes", fire(good) == 0)
    check("stage_artifact.bad_enum_rejected", fire(bad) == 2)
    try:
        os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))
    except OSError:
        pass


def main() -> int:
    print("ARCH-H2 topology + hooks fixtures")
    test_topology()
    test_hook_wiring()
    test_spawn_allowlist()
    test_write_scope()
    test_bash_runner()
    test_stage_artifact_check()

    passed = sum(1 for _, ok, _ in results if ok)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        extra = f"  ({detail})" if (detail and not ok) else ""
        print(f"  [{tag}] {name}{extra}")
    total = len(results)
    print(f"\n{passed}/{total} topology guards fired as expected")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
