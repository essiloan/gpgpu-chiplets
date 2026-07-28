#!/home/s8/Babel/.venv/bin/python
"""Run module dependency analysis and generate topologically-ordered file list.

Ordering: leaf modules first, top module last (Genus/Xcelium-friendly).
Uses sv_module_regex helpers to extract module definitions + instantiations,
builds a dependency graph, and topo-sorts via Kahn's algorithm with cycle
detection. On a cycle, returns status:"error" naming the cycle.
"""
import json
import sys
from pathlib import Path

# Import the shared SV regex helpers from the sibling lib/ directory.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
from sv_module_regex import extract_modules, extract_instantiations


def _strip_inline_comment(line: str) -> str:
    """Remove a trailing inline `# ...` or `// ...` comment (see parse_filelist)."""
    for marker in ("#", "//"):
        idx = line.find(marker)
        if idx != -1:
            line = line[:idx]
    return line.strip()


def _resolve_files(filelist_path: str, project_dir: str) -> list:
    base = Path(project_dir)
    files = []
    for line in Path(filelist_path).read_text().splitlines():
        line = line.strip()
        if not line or line.startswith(("#", "//")):
            continue
        line = _strip_inline_comment(line)
        if not line.endswith((".v", ".sv")):
            continue
        fpath = Path(line) if Path(line).is_absolute() else base / line
        if fpath.exists():
            files.append(str(fpath))
    return files


def analyze(filelist_path: str, project_dir: str) -> dict:
    """Analyze module dependencies and return topologically ordered file list.

    Consumes an EXISTING file list / source manifest (it does not recursively
    discover files itself) and topologically orders it. Duplicate module
    definitions across files and instantiated-but-undefined modules are surfaced
    as EXPLICIT findings (`duplicate_modules` / `unresolved_modules`) rather than
    being silently resolved first-wins.
    """
    files = _resolve_files(filelist_path, project_dir)

    # Map each defined module name -> file that defines it.
    module_to_file = {}
    # Track ALL files that define each module name (to surface duplicates).
    module_definitions: dict[str, list[str]] = {}
    # Map each file -> set of module names it instantiates.
    file_instances = {}
    for fpath in files:
        source = Path(fpath).read_text(errors="replace")
        defined = [m["name"] for m in extract_modules(source) if m.get("name")]
        for name in defined:
            module_definitions.setdefault(name, [])
            if fpath not in module_definitions[name]:
                module_definitions[name].append(fpath)
            # First definition wins for graph building; duplicates reported below.
            module_to_file.setdefault(name, fpath)
        file_instances[fpath] = {
            i["module"] for i in extract_instantiations(source) if i.get("module")
        }

    # Explicit findings: module names defined in more than one file.
    duplicate_modules = [
        {"module": name, "files": sorted(defs)}
        for name, defs in sorted(module_definitions.items())
        if len(defs) > 1
    ]

    # Explicit findings: instantiated modules with no in-project definition.
    # (Filtered against a small set of common library/primitive names is left to
    # the caller; here we report every unresolved instance name verbatim.)
    unresolved: dict[str, list[str]] = {}
    for fpath in files:
        for inst_mod in sorted(file_instances.get(fpath, set())):
            if inst_mod not in module_to_file:
                unresolved.setdefault(inst_mod, [])
                if fpath not in unresolved[inst_mod]:
                    unresolved[inst_mod].append(fpath)
    unresolved_modules = [
        {"module": name, "instantiated_in": sorted(where)}
        for name, where in sorted(unresolved.items())
    ]

    # Build dependency graph between files (only edges to in-project modules).
    # deps[f] = set of files that f depends on (its instantiated submodules).
    deps = {f: set() for f in files}
    for fpath in files:
        for inst_mod in file_instances.get(fpath, set()):
            dep_file = module_to_file.get(inst_mod)
            if dep_file and dep_file != fpath:
                deps[fpath].add(dep_file)

    # Kahn's algorithm: emit a file only after all its dependencies are emitted,
    # so leaf modules appear first and the top module appears last.
    in_degree = {f: len(deps[f]) for f in files}
    dependents = {f: set() for f in files}
    for f in files:
        for d in deps[f]:
            dependents[d].add(f)

    ready = sorted([f for f in files if in_degree[f] == 0])
    ordered = []
    while ready:
        node = ready.pop(0)
        ordered.append(node)
        new_ready = []
        for dep in sorted(dependents[node]):
            in_degree[dep] -= 1
            if in_degree[dep] == 0:
                new_ready.append(dep)
        ready = sorted(ready + new_ready)

    # Warnings surfaced in the JSON output; exit behavior is unchanged (a cycle
    # is still status:error; duplicate/unresolved are non-fatal warnings).
    warnings = []
    if duplicate_modules:
        warnings.append(
            f"{len(duplicate_modules)} duplicate module definition(s) "
            f"(first-wins used for ordering): "
            + ", ".join(d["module"] for d in duplicate_modules)
        )
    if unresolved_modules:
        warnings.append(
            f"{len(unresolved_modules)} instantiated module(s) not defined in any "
            f"listed file: " + ", ".join(u["module"] for u in unresolved_modules)
        )

    if len(ordered) != len(files):
        cycle_nodes = sorted(f for f in files if in_degree[f] > 0)
        return {
            "ordered_files": [],
            "total": len(files),
            "status": "error",
            "error": "dependency cycle detected",
            "cycle": cycle_nodes,
            "duplicate_modules": duplicate_modules,
            "unresolved_modules": unresolved_modules,
            "warnings": warnings,
        }

    return {
        "ordered_files": ordered,
        "total": len(ordered),
        "status": "complete",
        "duplicate_modules": duplicate_modules,
        "unresolved_modules": unresolved_modules,
        "warnings": warnings,
    }


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <file_list.f> <project_dir>", file=sys.stderr)
        sys.exit(1)
    result = analyze(sys.argv[1], sys.argv[2])
    print(json.dumps(result, indent=2))
