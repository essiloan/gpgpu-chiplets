#!/home/s8/Babel/.venv/bin/python
"""Audit cadence_harness layout, deployment readiness, and server tool bindings."""
import argparse
import getpass
import glob
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ALLOWED_ROOT_FILES = {".gitignore", "README.md"}
ALLOWED_ROOT_DIRS = {".claude", "doc"}
GENERATED_ROOT_ARTIFACTS = {"genus.cmd", "genus.log"}
REQUIRED_CLAUDE_FILES = [
    "CLAUDE.md",
    "settings.json",
    "identity.json",
    "cadence-harness.json",
    "scripts/cadence_env.sh",
    "references/server_asap7_inventory.md",
]


def _expand(raw):
    return Path(os.path.expandvars(os.path.expanduser(raw))).resolve()


def _expand_no_resolve(raw):
    return Path(os.path.expandvars(os.path.expanduser(raw))).absolute()


def _rel(path, base):
    try:
        return str(path.relative_to(base))
    except ValueError:
        return str(path)


def _run_first_line(cmd):
    try:
        proc = subprocess.run(cmd, text=True, capture_output=True, timeout=8)
    except Exception as exc:  # noqa: BLE001 - audit must report, not crash
        return "probe-failed: %s" % exc
    text = (proc.stdout or "") + (proc.stderr or "")
    for line in text.splitlines():
        line = line.strip()
        if line:
            return line[:240]
    return ""



def audit_python_runtime(root):
    expected = (root / ".venv" / "bin" / "python").absolute()
    raw = os.environ.get("BB_CAD_PYTHON", str(expected))
    path = _expand_no_resolve(raw)
    failures = []
    if str(path) != str(expected):
        failures.append("wrong-python-entry:%s expected=%s" % (path, expected))
    if not path.is_file() or not os.access(str(path), os.X_OK):
        failures.append("missing-or-not-executable:BB_CAD_PYTHON:%s" % path)
    version = _run_first_line([str(path), "-c", "import sys; print(sys.executable + '|' + sys.version.split()[0])"]) if path.exists() else None
    if version and not version.startswith(str(expected) + "|"):
        failures.append("wrong-python-sys-executable:%s expected-prefix=%s|" % (version, expected))
    return {
        "valid": not failures,
        "expected": str(expected),
        "path": str(path),
        "realpath": str(path.resolve()) if path.exists() else None,
        "version": version,
        "failures": failures,
    }

def audit_pdk():
    pdk_root = _expand(os.environ.get("ASAP7_ROOT", "~/PDK/asap7"))
    sc = _expand(os.environ.get("SC7P5T_28", str(pdk_root / "asap7sc7p5t_28")))
    tech_lef = _expand(os.environ.get("BB_ASAP7_TECH_LEF", str(sc / "techlef_misc" / "asap7_tech_1x_201209.lef")))
    cell_glob = os.path.expandvars(os.path.expanduser(os.environ.get("BB_ASAP7_CELL_LEF_GLOB", str(sc / "LEF" / "*.lef"))))
    qrc = _expand(os.environ.get("BB_ASAP7_QRC_TECH_FILE", str(sc / "qrc" / "qrcTechFile_typ03_scaled4xV06")))
    stream_map = _expand(os.environ.get("BB_ASAP7_STREAMOUT_MAP", str(pdk_root / "asap7_pdk_r1p7" / "cdslib" / "asap7_TechLib_10" / "asap7_fromAPR_08b.layermap")))
    nldm = sc / "LIB" / "NLDM"

    failures = []
    warnings = []
    for label, item in [
        ("ASAP7_ROOT", pdk_root),
        ("SC7P5T_28", sc),
        ("BB_ASAP7_TECH_LEF", tech_lef),
        ("BB_ASAP7_QRC_TECH_FILE", qrc),
        ("BB_ASAP7_STREAMOUT_MAP", stream_map),
    ]:
        if not item.exists():
            failures.append("missing:%s:%s" % (label, item))

    cell_lefs = sorted(glob.glob(cell_glob))
    if not cell_lefs:
        failures.append("missing:BB_ASAP7_CELL_LEF_GLOB:%s" % cell_glob)

    lib_files = sorted(nldm.glob("*.lib"))
    lib_archives = sorted(nldm.glob("*.lib.7z"))
    if not lib_files and not lib_archives:
        failures.append("missing:NLDM_LIB_OR_ARCHIVE:%s" % nldm)
    elif not lib_files and lib_archives:
        warnings.append("ASAP7 NLDM Liberty archives exist but extracted *.lib files were not found; Genus/Innovus timing flows require extraction or BB_GENUS_LIB_GLOB override")

    return {
        "valid": not failures,
        "root": str(pdk_root),
        "standard_cell_root": str(sc),
        "tech_lef": str(tech_lef),
        "cell_lef_glob": cell_glob,
        "cell_lef_count": len(cell_lefs),
        "qrc_tech_file": str(qrc),
        "streamout_map": str(stream_map),
        "nldm_lib_count": len(lib_files),
        "nldm_archive_count": len(lib_archives),
        "failures": failures,
        "warnings": warnings,
    }


def _resolve_tool(name, env_names):
    for env_name in env_names:
        raw = os.environ.get(env_name)
        if raw:
            p = _expand_no_resolve(raw)
            if p.is_file() and os.access(str(p), os.X_OK):
                return p
    native = _expand_no_resolve(os.environ.get("BB_CAD_NATIVE_OSS_BIN", "~/.local/bin")) / name
    if native.is_file() and os.access(str(native), os.X_OK):
        return native
    found = shutil.which(name)
    return Path(found).absolute() if found else None



def audit_command_coverage(root):
    claude = root / ".claude"
    skills_dir = claude / "skills"
    commands_dir = claude / "commands"
    failures = []
    warnings = []
    skills = []
    commands = set()

    if not skills_dir.is_dir():
        failures.append("missing:skills_dir:%s" % skills_dir)
    else:
        for skill_md in sorted(skills_dir.glob("*/SKILL.md")):
            name = skill_md.parent.name
            if not name.startswith("_"):
                skills.append(name)
    if not commands_dir.is_dir():
        failures.append("missing:commands_dir:%s" % commands_dir)
    else:
        commands = {p.stem for p in commands_dir.glob("*.md")}

    public_bb = [name for name in skills if name.startswith("bb-")]
    missing = [name for name in public_bb if name not in commands]
    stale = [name for name in commands if name.startswith("bb-") and name not in public_bb]
    if missing:
        failures.extend("missing:command:%s" % name for name in missing)
    if stale:
        warnings.extend("stale-command-without-skill:%s" % name for name in stale)

    return {
        "valid": not failures,
        "public_skill_count": len(public_bb),
        "command_count": len(commands),
        "missing_commands": missing,
        "stale_commands": stale,
        "failures": failures,
        "warnings": warnings,
    }


_RESOURCE_REF_RE = re.compile(
    r"(?P<path>(?:\.claude/(?:skills/[A-Za-z0-9_-]+/)?)?"
    r"(?:scripts|references|assets|Gotcha|templates|knowledge|schemas)/"
    r"[A-Za-z0-9_./-]+\.(?:py|sh|tcl|tmpl|cfg|md|json|sv))"
)

# Prose citations in agent prompts (bba-*.md): references/<name>.md, wiki/{cbb,protocols,codingstyle}/<name>.md,
# and schemas/<name>.json. These are NOT covered by _RESOURCE_REF_RE because they appear in prose / trailing
# `references:` lists without the `.claude/` prefix and outside skill-owned directories. Captures the bare
# relative path (e.g. "references/tool_versions.md", "wiki/cbb/sync/2ff-sync.md", "schemas/mas.schema.json").
# Globs (e.g. "wiki/cbb/*.md") and bare directory refs (e.g. "wiki/cbb/") are excluded by the filename
# character class which requires at least one non-* character followed by .md/.json.
_AGENT_CITATION_RE = re.compile(
    r"(?P<path>"
    r"(?:references|wiki/(?:cbb|protocols|codingstyle))/[A-Za-z0-9_./-]+\.(?:md|json)"
    r"|schemas/[A-Za-z0-9_./-]+\.json"
    r")"
)
# Trailing punctuation/quotes/backticks that may cling to a captured path in prose.
_TRAILING_PUNCT_RE = re.compile(r"[`'\"\)\]\.,;:]+$")
# Generic placeholders that should not be treated as real file citations even if they match the regex.
_PLACEHOLDER_TOKENS = ("<name>", "<design>", "<x>", "<tool>", "<file>")


def _strip_citation(ref):
    ref = _TRAILING_PUNCT_RE.sub("", ref)
    return ref


def _resolve_agent_citation(root, ref):
    """Resolve a prose citation from an agent prompt to its absolute path under the project root.

    references/<f>     -> <root>/.claude/references/<f>
    schemas/<f>        -> <root>/.claude/schemas/<f>
    wiki/<sub>/<f>     -> <root>/wiki/<sub>/<f>
    """
    if ref.startswith("references/"):
        return root / ".claude" / ref
    if ref.startswith("schemas/"):
        return root / ".claude" / ref
    if ref.startswith("wiki/"):
        return root / ref
    return root / ref


def _read_text(path):
    try:
        return path.read_text(errors="replace")
    except OSError:
        return ""


def _resolve_resource_ref(root, owner_dir, ref):
    if ref.startswith(".claude/"):
        return root / ref
    if ref.startswith("schemas/"):
        return root / ".claude" / ref
    return owner_dir / ref


def audit_surface_integrity(root):
    claude = root / ".claude"
    failures = []
    warnings = []
    stats = {
        "agents": 0,
        "commands": 0,
        "skills": 0,
        "skill_resource_refs": 0,
        "agent_citations": 0,
        "hooks_registered": 0,
        "python_files": 0,
    }

    agents = {}
    agents_dir = claude / "agents"
    if agents_dir.is_dir():
        for path in sorted(agents_dir.glob("*.md")):
            stats["agents"] += 1
            text = _read_text(path)
            name_match = re.search(r"^name:\s*([A-Za-z0-9_-]+)\s*$", text, re.M)
            if not name_match:
                failures.append("agent-missing-frontmatter-name:%s" % _rel(path, root))
                continue
            name = name_match.group(1)
            agents[name] = path
            if name != path.stem:
                failures.append("agent-name-stem-mismatch:%s name=%s" % (_rel(path, root), name))
    else:
        failures.append("missing:agents_dir:%s" % _rel(agents_dir, root))

    skills = {}
    skills_dir = claude / "skills"
    if skills_dir.is_dir():
        for path in sorted(skills_dir.glob("*/SKILL.md")):
            stats["skills"] += 1
            skills[path.parent.name] = path
    else:
        failures.append("missing:skills_dir:%s" % _rel(skills_dir, root))

    commands_dir = claude / "commands"
    if commands_dir.is_dir():
        for path in sorted(commands_dir.glob("*.md")):
            stats["commands"] += 1
            name = path.stem
            text = _read_text(path)
            if name.startswith("bba-") and name not in agents:
                failures.append("command-missing-agent:%s -> %s" % (_rel(path, root), name))
            if name.startswith("bb-") and name not in skills:
                failures.append("command-missing-skill:%s -> %s" % (_rel(path, root), name))
            if name.startswith(("bb-", "bba-")) and "$ARGUMENTS" not in text:
                warnings.append("command-no-arguments-placeholder:%s" % _rel(path, root))
    else:
        failures.append("missing:commands_dir:%s" % _rel(commands_dir, root))

    for skill_md in skills.values():
        text = _read_text(skill_md)
        seen = set()
        for match in _RESOURCE_REF_RE.finditer(text):
            ref = match.group("path")
            if ref in seen:
                continue
            seen.add(ref)
            stats["skill_resource_refs"] += 1
            target = _resolve_resource_ref(root, skill_md.parent, ref)
            if not target.exists():
                failures.append("skill-broken-resource:%s -> %s" % (_rel(skill_md, root), ref))

    # Prose citations in agent prompts (bba-*.md): references/<f>.md, wiki/{cbb,protocols,codingstyle}/<f>.md,
    # schemas/<f>.json. These point at harness knowledge assets that are easy to silently delete (a real prior
    # incident deleted references/tool_versions.md while agent prompts still cited it). Each citation must
    # resolve to a real file under the project root; otherwise the audit must fail.
    for agent_md in agents.values():
        text = _read_text(agent_md)
        seen = set()
        for match in _AGENT_CITATION_RE.finditer(text):
            ref = _strip_citation(match.group("path"))
            if not ref or ref in seen:
                continue
            if any(token in ref for token in _PLACEHOLDER_TOKENS):
                continue
            seen.add(ref)
            stats["agent_citations"] += 1
            target = _resolve_agent_citation(root, ref)
            if not target.exists():
                failures.append(
                    "agent_citation_unresolved:%s -> %s" % (_rel(agent_md, root), ref)
                )

    settings_path = claude / "settings.json"
    if settings_path.exists():
        try:
            settings = json.loads(settings_path.read_text())
        except json.JSONDecodeError as exc:
            failures.append("settings-json-invalid:%s:%s" % (_rel(settings_path, root), exc))
            settings = {}
        for event, entries in settings.get("hooks", {}).items():
            for entry in entries:
                for hook in entry.get("hooks", []):
                    cmd = hook.get("command", "")
                    stats["hooks_registered"] += 1
                    for match in re.finditer(r"\.claude/hooks/([^\" ]+)", cmd):
                        hp = claude / "hooks" / match.group(1)
                        if not hp.exists():
                            failures.append("settings-hook-missing-file:%s:%s" % (event, _rel(hp, root)))
    else:
        failures.append("missing:settings.json")

    expected_shebang = "#!/home/s8/Babel/.venv/bin/python"
    _SCRATCH = {"__pycache__", "deleted", "worktrees", ".trash", ".pytest_cache", "run_artifacts"}
    for path in sorted(claude.rglob("*.py")):
        if any(part in _SCRATCH for part in path.parts):
            continue
        stats["python_files"] += 1
        first = _read_text(path).splitlines()[:1]
        if first and first[0].startswith("#!") and first[0] != expected_shebang:
            failures.append("python-shebang-not-babel-venv:%s:%s" % (_rel(path, root), first[0]))

    generated_outside_run_artifacts = []
    for path in sorted(claude.rglob("*")):
        if not path.exists():
            continue
        if "run_artifacts" in path.parts:
            continue
        if path.name == "__pycache__" or path.suffix == ".pyc":
            generated_outside_run_artifacts.append(_rel(path, root))
    stats["generated_cache_count"] = len(generated_outside_run_artifacts)

    # ARCH-H0 (plan §26.3 item 7): command <-> agent <-> skill IO-contract checks.
    # A command trampoline must not promise single-invocation auto-handoff, and the
    # architecture-stage surfaces must not reintroduce the retired canonical paths
    # (spec_arch/ , spec_mas/ , prd/PRD.md). These are the exact contradictions
    # ARCH-H0 eliminated; the audit must fail closed if any of them regress.
    io_failures = _audit_io_contracts(root, claude, agents, skills)
    failures.extend(io_failures)

    return {
        "valid": not failures,
        "stats": stats,
        "generated_cache_outside_run_artifacts": generated_outside_run_artifacts[:40],
        "failures": failures,
        "warnings": warnings,
    }


# Retired canonical paths (baseline manifest canonical_paths.retired_paths). Any
# ACTIVE reference to these in an architecture-stage surface is a regression; a
# reference inside a "废止 / retired / historical" annotation is allowed.
_RETIRED_PATH_RE = re.compile(r"spec_arch/|spec_mas/|(?<![A-Za-z0-9_/])prd/PRD\.md")
_RETIRED_OK_TOKENS = ("废止", "retired", "历史", "historical", "已废止", "retired_paths")
_AUTO_HANDOFF_RE = re.compile(
    r"(single[- ]invocation|one[- ]shot).{0,40}(auto[- ]?handoff|自动.{0,4}handoff)",
    re.IGNORECASE,
)
# Architecture-stage surfaces whose IO contract ARCH-H0 froze.
_ARCH_STAGE_SKILLS = ("bb-prd", "bb-arch", "bb-mas", "bb-spec-review")


def _audit_io_contracts(root, claude, agents, skills):
    failures = []

    # (a) architecture-stage skills must not carry ACTIVE retired-path references.
    for skill_name in _ARCH_STAGE_SKILLS:
        skill_md = skills.get(skill_name)
        if not skill_md:
            failures.append("io-contract-missing-arch-skill:%s" % skill_name)
            continue
        for lineno, line in enumerate(_read_text(skill_md).splitlines(), 1):
            if _RETIRED_PATH_RE.search(line) and not any(t in line for t in _RETIRED_OK_TOKENS):
                failures.append(
                    "io-contract-retired-path:%s:%d" % (_rel(skill_md, root), lineno)
                )

    # (b) the bba-architect agent must not carry ACTIVE retired-path references.
    arch_agent = agents.get("bba-architect")
    if arch_agent:
        for lineno, line in enumerate(_read_text(arch_agent).splitlines(), 1):
            if _RETIRED_PATH_RE.search(line) and not any(t in line for t in _RETIRED_OK_TOKENS):
                failures.append(
                    "io-contract-retired-path:%s:%d" % (_rel(arch_agent, root), lineno)
                )

    # (c) no command trampoline may promise single-invocation auto-handoff.
    commands_dir = claude / "commands"
    if commands_dir.is_dir():
        for path in sorted(commands_dir.glob("*.md")):
            if _AUTO_HANDOFF_RE.search(_read_text(path)):
                failures.append("io-contract-auto-handoff-promise:%s" % _rel(path, root))

    return failures




def audit_project_layout(root):
    script = root / ".claude" / "scripts" / "maintain_project_layout.py"
    failures = []
    warnings = []
    if not script.exists():
        return {
            "valid": False,
            "script": str(script),
            "failures": ["missing:project-layout-script:%s" % script],
            "warnings": [],
            "result": None,
        }
    py = os.environ.get("BB_CAD_PYTHON") or sys.executable
    try:
        proc = subprocess.run(
            [py, str(script), "--root", str(root), "--check"],
            text=True,
            capture_output=True,
            timeout=30,
        )
    except Exception as exc:  # noqa: BLE001
        return {
            "valid": False,
            "script": str(script),
            "failures": ["project-layout-probe-failed:%s" % exc],
            "warnings": [],
            "result": None,
        }
    try:
        result = json.loads(proc.stdout or "{}")
    except json.JSONDecodeError:
        result = {"stdout": proc.stdout[-1000:], "stderr": proc.stderr[-1000:], "returncode": proc.returncode}
        failures.append("project-layout-invalid-json-output")
    if proc.returncode != 0:
        failures.append("project-layout-script-returncode:%s" % proc.returncode)
    if isinstance(result, dict):
        failures.extend(result.get("missing", []))
        warnings.extend(result.get("warnings", []))
    return {
        "valid": not failures,
        "script": str(script),
        "failures": failures,
        "warnings": warnings,
        "result": result,
    }

def audit_native_sim_tools():
    expected_bin = _expand(os.environ.get("BB_CAD_NATIVE_OSS_BIN", "~/.local/bin"))
    require_native = os.environ.get("BB_CAD_REQUIRE_NATIVE_OSS_SIM", "1") != "0"
    specs = [
        ("iverilog", ["BB_IVERILOG", "BB_CAD_IVERILOG"], ["-V"]),
        ("vvp", ["BB_VVP", "BB_CAD_VVP"], ["-V"]),
        ("verilator", ["BB_VERILATOR", "BB_CAD_VERILATOR"], ["--version"]),
        ("verilator_coverage", ["BB_VERILATOR_COVERAGE", "BB_CAD_VERILATOR_COVERAGE"], ["--version"]),
    ]
    failures = []
    tools = {}
    expected = str(expected_bin)
    for name, env_names, version_args in specs:
        path = _resolve_tool(name, env_names)
        if path is None:
            failures.append("missing:native-sim:%s" % name)
            tools[name] = {"path": None, "native_to_user": False, "version": None}
            continue
        path_s = str(path)
        real_s = str(path.resolve())
        native = (
            path_s == expected
            or path_s.startswith(expected + os.sep)
            or real_s == expected
            or real_s.startswith(expected + os.sep)
        )
        if require_native and not native:
            failures.append("not-user-native:%s:%s real=%s expected-prefix=%s" % (name, path_s, real_s, expected))
        tools[name] = {
            "path": path_s,
            "realpath": real_s,
            "native_to_user": native,
            "version": _run_first_line([path_s] + version_args),
        }
    return {
        "valid": not failures,
        "user": getpass.getuser(),
        "home": str(Path.home()),
        "expected_bin": expected,
        "require_native": require_native,
        "tools": tools,
        "failures": failures,
    }


def classify(root, claude_dir=None, check_pdk=False, check_native_sim=False, check_commands=False, check_python=False, check_surface_integrity=False, check_project_layout=False, mode="standalone"):
    root = root.resolve()
    claude = (claude_dir.resolve() if claude_dir else root / ".claude")
    if mode == "auto":
        mode = "standalone" if root.name == "cadence_harness" else "deployed"

    disallowed = []
    warnings = []

    if not root.exists():
        disallowed.append("missing:root:%s" % root)
    if not claude.exists():
        disallowed.append("missing:claude_dir:%s" % claude)
    elif claude.name != ".claude":
        warnings.append("claude_dir basename is not .claude: %s" % claude)

    if root.exists() and mode == "standalone":
        for item in root.iterdir():
            name = item.name
            if item.is_dir():
                if name not in ALLOWED_ROOT_DIRS:
                    disallowed.append("%s/" % name)
                continue
            if name in GENERATED_ROOT_ARTIFACTS:
                warnings.append("generated root artifact present: %s" % name)
            elif name not in ALLOWED_ROOT_FILES:
                disallowed.append(name)

        for item in [root / "CLAUDE.md", root / "scripts", root / "cadence_harness_设计与调研分析.md"]:
            if item.exists():
                disallowed.append(_rel(item, root))

        if not (root / "doc" / "cadence_harness_设计与调研分析.md").exists():
            warnings.append("doc/cadence_harness_设计与调研分析.md not found")
    elif mode == "deployed":
        # In deployed mode the project root is the real Babel repository; rtl/, designs/,
        # pyproject.toml, etc. are normal project assets and must not be flagged as harness
        # boundary violations. The harness boundary is the selected .claude directory.
        if (root / "cadence_harness_设计与调研分析.md").exists():
            disallowed.append("cadence_harness_设计与调研分析.md")
    else:
        disallowed.append("invalid-mode:%s" % mode)

    if claude.exists():
        missing = []
        for rel in REQUIRED_CLAUDE_FILES:
            item = claude / rel
            if not item.exists():
                missing.append(_rel(item, root))
        disallowed.extend("missing:%s" % item for item in missing)

    python_runtime = None
    if check_python:
        python_runtime = audit_python_runtime(root)
        if not python_runtime["valid"]:
            disallowed.extend(python_runtime["failures"])

    pdk = None
    if check_pdk:
        pdk = audit_pdk()
        warnings.extend(pdk["warnings"])
        if not pdk["valid"]:
            disallowed.extend(pdk["failures"])

    command_coverage = None
    if check_commands:
        command_coverage = audit_command_coverage(root)
        warnings.extend(command_coverage["warnings"])
        if not command_coverage["valid"]:
            disallowed.extend(command_coverage["failures"])

    native_sim = None
    if check_native_sim:
        native_sim = audit_native_sim_tools()
        if not native_sim["valid"]:
            disallowed.extend(native_sim["failures"])

    surface_integrity = None
    if check_surface_integrity:
        surface_integrity = audit_surface_integrity(root)
        warnings.extend(surface_integrity["warnings"])
        if not surface_integrity["valid"]:
            disallowed.extend(surface_integrity["failures"])

    project_layout = None
    if check_project_layout:
        project_layout = audit_project_layout(root)
        # Stable reports are not mandatory before a stage has run; expose them in
        # the nested result but do not make the global audit noisy.
        if not project_layout["valid"]:
            disallowed.extend(project_layout["failures"])

    return {
        "valid": not disallowed,
        "mode": mode,
        "root": str(root),
        "claude_dir": str(claude),
        "disallowed": sorted(disallowed),
        "warnings": warnings,
        "allowed_root_files": sorted(ALLOWED_ROOT_FILES),
        "allowed_root_dirs": sorted(ALLOWED_ROOT_DIRS),
        "python_runtime": python_runtime,
        "pdk": pdk,
        "command_coverage": command_coverage,
        "native_sim_tools": native_sim,
        "surface_integrity": surface_integrity,
        "project_layout": project_layout,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".", help="project root; standalone cadence_harness root or deployed Babel root")
    ap.add_argument("--claude-dir", default=None, help="override .claude directory for deployment dry-runs")
    ap.add_argument("--mode", default="standalone", choices=["standalone", "deployed", "auto"], help="standalone enforces a clean cadence_harness root; deployed allows normal Babel project assets")
    ap.add_argument("--check-pdk", action="store_true", help="also validate Chiplet_Server ASAP7 paths")
    ap.add_argument("--check-python", action="store_true", help="also validate all harness Python calls are pinned to Babel uv .venv/bin/python")
    ap.add_argument("--check-commands", action="store_true", help="also validate public bb-* skills have slash command trampolines")
    ap.add_argument("--check-native-sim", action="store_true", help="also validate user-native Icarus Verilog / Verilator paths")
    ap.add_argument("--check-surface-integrity", action="store_true", help="also validate agents/commands/hooks/skills resource integrity")
    ap.add_argument("--check-project-layout", action="store_true", help="also validate Babel project-side Cadence full-flow design/platform directories")
    args = ap.parse_args()

    result = classify(
        Path(args.root),
        Path(args.claude_dir) if args.claude_dir else None,
        check_pdk=args.check_pdk,
        check_native_sim=args.check_native_sim,
        check_commands=args.check_commands,
        check_python=args.check_python,
        check_surface_integrity=args.check_surface_integrity,
        check_project_layout=args.check_project_layout,
        mode=args.mode,
    )
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
