#!/home/s8/Babel/.venv/bin/python
"""rtl_workgraph.py — partition MAS modules into leasable RTL work packages + lease them.

From the MAS module list + the source manifest + the ownership manifest, this builds a set of
work packages (rtl_work_package.schema.json). Each package bounds one worker:
  scope               human-readable
  assigned_modules    modules the package authors
  allowed_write_paths concrete write scope, drawn from scoped-write / authorized-write sets
  read_only_deps      frozen core / reused CBB / MAS the worker may read but not edit
  acceptance_checks   per-module lint + elaboration + interface conformance
  concurrency_group   packages sharing a group may NOT run concurrently (write-scope conflict)
  depends_on          package_ids that must complete first (topologically ordered)

Emits designs/<name>/rtl/work_packages/<package_id>.json + index.json (topo order).

Leasing mirrors pd_resource_lock.py (fcntl.flock is the truth; a JSON sidecar is diagnostics
only). Each lease/heartbeat/complete/release also emits a WORK_PACKAGE_* event by shelling to
rtl_event_journal.py append (best-effort; the flock, not the journal, is the state authority).

Subcommands: build | lease | heartbeat | complete | release | status
Fail-closed typed_status: pass | fail | tool_error | not_run | partial | unknown.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

# scripts/ -> .claude/ -> HARNESS_ROOT
_HERE = Path(__file__).resolve()
HARNESS_ROOT = _HERE.parents[2]
SCHEMA_DIR = _HERE.parents[1] / "schemas"
WORK_PACKAGE_SCHEMA = SCHEMA_DIR / "rtl_work_package.schema.json"
ASSIGNMENT_SCHEMA = SCHEMA_DIR / "rtl_workgraph_assignment.schema.json"
EVENT_JOURNAL = _HERE.parent / "rtl_event_journal.py"
PYTHON = "/home/s8/Babel/.venv/bin/python"

sys.path.insert(0, str(_HERE.parent))
import rtl_ownership  # noqa: E402

WRITABLE_PERMISSIONS = {"authorized-write", "scoped-write"}


# --------------------------------------------------------------------------- #
# atomic write
# --------------------------------------------------------------------------- #
def _atomic_write_json(target: Path, payload: dict) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    lock_path = target.with_suffix(target.suffix + ".lock")
    fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        data = json.dumps(payload, indent=2, ensure_ascii=False)
        tmp = tempfile.NamedTemporaryFile(
            "w", encoding="utf-8", dir=str(target.parent),
            prefix=target.name + ".", suffix=".tmp", delete=False)
        try:
            tmp.write(data)
            tmp.flush()
            os.fsync(tmp.fileno())
        finally:
            tmp.close()
        os.replace(tmp.name, target)
        dirfd = os.open(str(target.parent), os.O_DIRECTORY)
        try:
            os.fsync(dirfd)
        finally:
            os.close(dirfd)
    finally:
        fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


# --------------------------------------------------------------------------- #
# event emission (best-effort shell to rtl_event_journal.py append)
# --------------------------------------------------------------------------- #
def _emit_event(events_path: Path, flow_id: str, event: str, **fields) -> dict:
    """Shell to rtl_event_journal.py append. Best-effort: the flock is the truth, the
    journal is durable-record-if-available. Never raises (missing journal != lease failure).

    The journal's CLI places --events/--flow-id BEFORE the `append` subcommand, then accepts
    only --event/--stage/--rtl-candidate-id/--work-package-id/--artifact/--reason.
    """
    if not EVENT_JOURNAL.is_file():
        return {"emitted": False, "reason": "rtl_event_journal.py not present"}
    allowed = {"stage", "rtl_candidate_id", "work_package_id", "artifact", "reason"}
    cmd = [PYTHON, str(EVENT_JOURNAL),
           "--events", str(events_path), "--flow-id", flow_id,
           "append", "--event", event]
    for k, v in fields.items():
        if v is not None and k in allowed:
            cmd += [f"--{k.replace('_', '-')}", str(v)]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
        return {"emitted": r.returncode == 0, "rc": r.returncode,
                "stderr": r.stderr.strip()[:400]}
    except Exception as exc:  # noqa: BLE001
        return {"emitted": False, "reason": str(exc)}


# --------------------------------------------------------------------------- #
# MAS + manifest loading
# --------------------------------------------------------------------------- #
def _load_json(path: Path) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def _mas_modules(mas: dict) -> list[dict]:
    """Extract the module list from a MAS doc. Tolerant of a few shapes:
    top-level 'modules', or nested under 'microarchitecture'/'design'."""
    for key in ("modules", "module_list"):
        if isinstance(mas.get(key), list):
            return mas[key]
    for parent in ("microarchitecture", "design", "architecture"):
        sub = mas.get(parent)
        if isinstance(sub, dict) and isinstance(sub.get("modules"), list):
            return sub["modules"]
    return []


def _module_name(m) -> str:
    if isinstance(m, str):
        return m
    if isinstance(m, dict):
        return m.get("name") or m.get("module_name") or m.get("module") or m.get("id") or ""
    return ""


def _load_assignment(path: Path | None) -> dict:
    """Load the contract worker's judged module→unit assignment (Gap-B seam).

    Real MAS `modules[]` carry only name/interface/reuse — no `path`, no `depends_on`.
    Without a seam, every module collapses into ONE package and the disjoint-implementer
    fan-out has nothing to partition on. `bba-rtl-contract` self-judges a functional-unit
    taxonomy (§ "Functional-unit taxonomy"); this file carries that judgement into the
    deterministic builder. Shape:

        {"assignments": {
            "<module_name>": {"set_id": "<writable set_id>",   # optional: direct set select
                               "path": "rtl/<unit>/<mod>.sv",   # optional: classified via ownership
                               "depends_on": ["<other_module>", ...]}  # optional: intra-design edges
        }}

    Absent file → {} (build falls back to path-based classification and flags degradation)."""
    if not path:
        return {}
    data = _load_json(Path(path))
    a = data.get("assignments", data)
    return a if isinstance(a, dict) else {}


def validate_assignment(assignment_path: Path, manifest_path: Path, mas_path: Path,
                        base: Path) -> dict:
    """Deterministically check a judged workgraph_assignment.json (Gap-B seam).

    The functional-unit CLUSTERING is the contract worker's judgment, but the ARTIFACT is
    machine-checked so a bad judgment fails closed rather than silently collapsing the fan-out:
      1. schema-valid against rtl_workgraph_assignment.schema.json;
      2. every set_id references a WRITABLE set in the ownership manifest (or a path that
         classifies into one);
      3. every assigned key AND every depends_on target is a real MAS module name;
      4. depends_on has no self-edge.
    Returns {typed_status, errors[], covered_modules, uncovered_modules}."""
    errors: list[str] = []
    try:
        from jsonschema import Draft7Validator
        schema = _load_json(ASSIGNMENT_SCHEMA)
        data = _load_json(Path(assignment_path))
        for e in Draft7Validator(schema).iter_errors(data):
            errors.append(f"schema: {e.message} at {list(e.absolute_path)}")
    except Exception as exc:  # noqa: BLE001
        return {"typed_status": "tool_error", "errors": [f"schema/load failure: {exc}"]}

    assignments = _load_assignment(Path(assignment_path))
    manifest = rtl_ownership.load_manifest(manifest_path)
    writable_ids = {s.get("set_id") for s in _writable_sets(manifest)}
    mas_modules = {n for n in (_module_name(m) for m in _mas_modules(_load_json(mas_path))) if n}

    for mod, asg in assignments.items():
        if mod not in mas_modules:
            errors.append(f"assignment key '{mod}' is not a MAS module")
        if not isinstance(asg, dict):
            continue
        sid, path = asg.get("set_id"), asg.get("path")
        if sid is not None and sid not in writable_ids:
            errors.append(f"'{mod}'.set_id '{sid}' is not a writable set in the ownership manifest")
        elif sid is None and path:
            c = rtl_ownership.classify(manifest, path, base)
            if not (c["matched"] and c["permission"] in WRITABLE_PERMISSIONS):
                errors.append(f"'{mod}'.path '{path}' does not classify into a writable set")
        elif sid is None and not path:
            errors.append(f"'{mod}' has neither set_id nor path")
        for dep in (asg.get("depends_on") or []):
            if dep == mod:
                errors.append(f"'{mod}' depends_on itself")
            elif dep not in mas_modules:
                errors.append(f"'{mod}'.depends_on '{dep}' is not a MAS module")

    covered = sorted(m for m in assignments if m in mas_modules)
    uncovered = sorted(mas_modules - set(assignments))
    return {
        "typed_status": "pass" if not errors else "fail",
        "errors": errors,
        "covered_modules": covered,
        "uncovered_modules": uncovered,
    }



# --------------------------------------------------------------------------- #
# partitioning
# --------------------------------------------------------------------------- #
def _writable_sets(manifest: dict) -> list[dict]:
    return [s for s in manifest.get("source_sets", [])
            if s.get("permission") in WRITABLE_PERMISSIONS]


def _readonly_deps(manifest: dict) -> list[str]:
    return [s.get("path_glob") for s in manifest.get("source_sets", [])
            if s.get("permission") in ("read-only", "read-only-reuse", "read-only-exact-digest")]


def _acceptance_checks(module_name: str) -> list[dict]:
    return [
        {"check": "per_module_lint", "target": module_name, "engine": "slang", "must": "clean"},
        {"check": "elaboration", "target": module_name, "must": "elaborates"},
        {"check": "interface_conformance", "target": module_name, "must": "matches_mas"},
    ]


def build(mas_path: Path, manifest_path: Path, base: Path,
          design_name: str, out_dir: Path, assignment_path: Path | None = None) -> dict:
    """Partition MAS modules into work packages, one per writable set the module maps into.

    Grouping rule (in priority order):
      1. the contract worker's judged assignment (--assignment): module → {set_id|path, depends_on};
      2. an explicit per-module 'path' in the MAS (classified via the ownership manifest);
      3. otherwise the default scoped-write set (generated_integration).

    All modules mapping to the same writable set share one package and one concurrency_group
    (they contend for that write scope). depends_on is drawn from the assignment first, then from
    an optional per-module 'depends_on'/'submodules' list in the MAS.

    Degradation guard: real MAS modules carry no path/depends_on. When NO assignment is given AND
    no module declares a path, every module collapses into a single package. That is almost never
    the intended fan-out, so the index records `degraded: true` + a `degradation_reason`; the
    coordinator treats a degraded graph as a contract blocker rather than a silent 1-package flow.
    """
    mas = _load_json(mas_path)
    manifest = rtl_ownership.load_manifest(manifest_path)
    modules = _mas_modules(mas)
    writable = _writable_sets(manifest)
    ro_deps = _readonly_deps(manifest)
    assignment = _load_assignment(assignment_path)

    if not writable:
        return {"typed_status": "fail", "error": "no writable (authorized-write/scoped-write) sets in ownership manifest"}
    if not modules:
        return {"typed_status": "fail", "error": "no modules found in MAS"}

    # Default target set = the first scoped-write set (generated_integration), else first writable.
    default_set = next((s for s in writable if s.get("permission") == "scoped-write"), writable[0])
    writable_ids = {s.get("set_id") for s in writable}

    # group modules by their target writable set
    groups: dict[str, dict] = {}
    module_to_pkg: dict[str, str] = {}
    used_assignment = False
    for m in modules:
        name = _module_name(m)
        if not name:
            continue
        target = default_set
        asg = assignment.get(name) if isinstance(assignment.get(name), dict) else None
        # (1) judged assignment: explicit set_id wins; else a judged path is classified
        if asg:
            if asg.get("set_id") in writable_ids:
                target = next((s for s in writable if s.get("set_id") == asg["set_id"]), target)
                used_assignment = True
            elif asg.get("path"):
                c = rtl_ownership.classify(manifest, asg["path"], base)
                if c["matched"] and c["permission"] in WRITABLE_PERMISSIONS:
                    target = next((s for s in writable if s.get("set_id") == c["set_id"]), target)
                    used_assignment = True
        # (2) explicit per-module MAS path
        if target is default_set and isinstance(m, dict) and m.get("path"):
            c = rtl_ownership.classify(manifest, m["path"], base)
            if c["matched"] and c["permission"] in WRITABLE_PERMISSIONS:
                target = next((s for s in writable if s.get("set_id") == c["set_id"]), target)
        set_id = target.get("set_id")
        if not isinstance(set_id, str) or not set_id:
            return {"typed_status": "fail",
                    "error": f"writable set for module '{name}' has no set_id: {target!r}"}
        g = groups.setdefault(set_id, {
            "set": target, "modules": [], "module_meta": {}})
        g["modules"].append(name)
        # fold the judged depends_on into the module meta so the DAG edge pass sees it
        meta = dict(m) if isinstance(m, dict) else {}
        if asg and asg.get("depends_on"):
            meta = {**meta, "depends_on": asg["depends_on"]}
        g["module_meta"][name] = meta
        module_to_pkg[name] = f"WP-{set_id}"

    packages = []
    for set_id, g in sorted(groups.items()):
        target = g["set"]
        pkg_id = f"WP-{set_id}"
        # depends_on: any package owning a module this group's modules depend on
        deps: set[str] = set()
        for mname in g["modules"]:
            meta = g["module_meta"].get(mname, {})
            for dep in (meta.get("depends_on") or meta.get("submodules") or []):
                dep_name = _module_name(dep)
                dep_pkg = module_to_pkg.get(dep_name)
                if dep_pkg and dep_pkg != pkg_id:
                    deps.add(dep_pkg)
        acceptance = []
        for mname in sorted(g["modules"]):
            acceptance += _acceptance_checks(mname)
        pkg = {
            "schema_version": "1.0",
            "package_id": pkg_id,
            "design_name": design_name or manifest.get("design_name"),
            "scope": f"Author {len(g['modules'])} module(s) into set '{set_id}' "
                     f"({target.get('permission')}: {target.get('path_glob')})",
            "assigned_modules": sorted(g["modules"]),
            "allowed_write_paths": [target.get("path_glob")],
            "read_only_deps": ro_deps,
            "acceptance_checks": acceptance,
            "concurrency_group": set_id,
            "depends_on": sorted(deps),
            "owner_worker": None,
            "mas_excerpt_refs": [],
            "status": "pending",
        }
        packages.append(pkg)

    # topological order by depends_on (Kahn); cycle -> fail-closed
    ordered_ids, cycle = _topo_order(packages)
    schema_errs = _validate_packages(packages)

    # Degradation guard: a single package with no judged assignment and no MAS paths means the
    # module→unit taxonomy never reached the builder — the fan-out silently collapsed.
    degraded = (len(packages) <= 1 and not used_assignment
                and not any(isinstance(m, dict) and m.get("path") for m in modules))
    degradation_reason = None
    if degraded:
        degradation_reason = (
            f"all {len(modules)} MAS modules collapsed into {len(packages)} package: no "
            "--assignment provided and no module declares a 'path'. bba-rtl-contract must supply "
            "a judged module→unit assignment (see rtl_workgraph.py _load_assignment) so implementers "
            "fan out on disjoint write-sets.")

    if cycle:
        status = "fail"
    elif schema_errs:
        status = "fail"
    else:
        status = "pass"

    # write each package + index
    out_dir.mkdir(parents=True, exist_ok=True)
    for pkg in packages:
        _atomic_write_json(out_dir / f"{pkg['package_id']}.json", pkg)
    index = {
        "schema_version": "1.0",
        "design_name": design_name or manifest.get("design_name"),
        "typed_status": status,
        "package_count": len(packages),
        "topological_order": ordered_ids,
        "cycle": cycle,
        "schema_errors": schema_errs,
        "degraded": degraded,
        "degradation_reason": degradation_reason,
        "assignment_used": used_assignment,
        "packages": [{"package_id": p["package_id"],
                      "concurrency_group": p["concurrency_group"],
                      "depends_on": p["depends_on"],
                      "assigned_modules": p["assigned_modules"]} for p in packages],
    }
    _atomic_write_json(out_dir / "index.json", index)
    return index


def _topo_order(packages: list[dict]) -> tuple[list[str], list[str]]:
    ids = [p["package_id"] for p in packages]
    deps = {p["package_id"]: set(d for d in p["depends_on"] if d in ids) for p in packages}
    in_deg = {pid: len(deps[pid]) for pid in ids}
    dependents = {pid: set() for pid in ids}
    for pid in ids:
        for d in deps[pid]:
            dependents[d].add(pid)
    ready = sorted([pid for pid in ids if in_deg[pid] == 0])
    ordered = []
    while ready:
        n = ready.pop(0)
        ordered.append(n)
        nxt = []
        for dep in sorted(dependents[n]):
            in_deg[dep] -= 1
            if in_deg[dep] == 0:
                nxt.append(dep)
        ready = sorted(ready + nxt)
    if len(ordered) != len(ids):
        return [], sorted(pid for pid in ids if in_deg[pid] > 0)
    return ordered, []


def _validate_packages(packages: list[dict]) -> list[str]:
    try:
        from jsonschema import Draft7Validator
    except Exception as exc:  # noqa: BLE001
        return [f"jsonschema unavailable: {exc}"]
    try:
        schema = _load_json(WORK_PACKAGE_SCHEMA)
    except Exception as exc:  # noqa: BLE001
        return [f"cannot load work package schema: {exc}"]
    v = Draft7Validator(schema)
    errs = []
    for p in packages:
        for e in v.iter_errors(p):
            errs.append(f"{p['package_id']}: {'/'.join(str(x) for x in e.path) or '<root>'}: {e.message}")
    return errs


# --------------------------------------------------------------------------- #
# leasing (mirror pd_resource_lock.py: flock is truth, JSON is diagnostics)
# --------------------------------------------------------------------------- #
def _lease_paths(out_dir: Path, package_id: str):
    d = out_dir / "leases"
    d.mkdir(parents=True, exist_ok=True)
    base = d / package_id
    return base.with_suffix(".lock"), base.with_suffix(".json")


def _pid_alive(pid) -> bool:
    if not pid:
        return False
    try:
        os.kill(int(pid), 0)
        return True
    except (OSError, ProcessLookupError, ValueError):
        return False


def _read_info(info_path: Path):
    if not info_path.is_file():
        return None
    try:
        return json.loads(info_path.read_text())
    except Exception:  # noqa: BLE001
        return None


def lease(out_dir: Path, package_id: str, worker: str,
          events_path: Path, flow_id: str) -> dict:
    lock_path, info_path = _lease_paths(out_dir, package_id)
    fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        info = _read_info(info_path)
        if info and info.get("host") == socket.gethostname() and not _pid_alive(info.get("pid")):
            return {"typed_status": "not_run", "leased": False,
                    "reason": "stale lease holder (dead pid) — retry to take over", "holder": info}
        return {"typed_status": "fail", "leased": False,
                "reason": "package already leased", "holder": info}
    info = {"package_id": package_id, "worker": worker, "pid": os.getpid(),
            "host": socket.gethostname(), "flow_id": flow_id,
            "leased_at": time.time(), "last_heartbeat": time.time()}
    info_path.write_text(json.dumps(info, indent=2))
    # NOTE: CLI is one-shot; we release the flock on exit (the JSON records the lease).
    ev = _emit_event(events_path, flow_id, "WORK_PACKAGE_LEASED",
                     work_package_id=package_id, stage="implementation")
    fcntl.flock(fd, fcntl.LOCK_UN)
    os.close(fd)
    return {"typed_status": "pass", "leased": True, "package_id": package_id,
            "worker": worker, "info_path": str(info_path), "event": ev}


def heartbeat(out_dir: Path, package_id: str, events_path: Path, flow_id: str) -> dict:
    _, info_path = _lease_paths(out_dir, package_id)
    info = _read_info(info_path)
    if not info:
        return {"typed_status": "fail", "ok": False, "reason": "no active lease"}
    info["last_heartbeat"] = time.time()
    info_path.write_text(json.dumps(info, indent=2))
    ev = _emit_event(events_path, flow_id or info.get("flow_id", ""),
                     "WORK_PACKAGE_HEARTBEAT", work_package_id=package_id, stage="implementation")
    return {"typed_status": "pass", "ok": True,
            "last_heartbeat": info["last_heartbeat"], "event": ev}


def complete(out_dir: Path, package_id: str, events_path: Path, flow_id: str) -> dict:
    _, info_path = _lease_paths(out_dir, package_id)
    info = _read_info(info_path)
    fid = flow_id or (info.get("flow_id", "") if info else "")
    ev = _emit_event(events_path, fid, "WORK_PACKAGE_COMPLETED",
                     work_package_id=package_id, stage="implementation")
    # mark the package file status if present
    pkg_path = out_dir / f"{package_id}.json"
    if pkg_path.is_file():
        try:
            pkg = json.loads(pkg_path.read_text())
            pkg["status"] = "completed"
            _atomic_write_json(pkg_path, pkg)
        except Exception:  # noqa: BLE001
            pass
    if info_path.is_file():
        info_path.unlink(missing_ok=True)
    return {"typed_status": "pass", "completed": True, "package_id": package_id, "event": ev}


def release(out_dir: Path, package_id: str, events_path: Path, flow_id: str) -> dict:
    _, info_path = _lease_paths(out_dir, package_id)
    info = _read_info(info_path)
    fid = flow_id or (info.get("flow_id", "") if info else "")
    if info_path.is_file():
        info_path.unlink(missing_ok=True)
    ev = _emit_event(events_path, fid, "WORK_PACKAGE_RELEASED",
                     work_package_id=package_id, stage="implementation",
                     reason="lease released without completion")
    return {"typed_status": "pass", "released": True, "package_id": package_id, "event": ev}


def status(out_dir: Path, package_id: str) -> dict:
    lock_path, info_path = _lease_paths(out_dir, package_id)
    info = _read_info(info_path)
    held = True
    try:
        fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_SH | fcntl.LOCK_NB)
            held = False
            fcntl.flock(fd, fcntl.LOCK_UN)
        except BlockingIOError:
            held = True
        os.close(fd)
    except OSError:
        held = False
    return {"typed_status": "pass", "package_id": package_id, "flock_held": held,
            "info": info, "holder_pid_alive": _pid_alive(info.get("pid")) if info else False}


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def main() -> int:
    ap = argparse.ArgumentParser(description="RTL work-package graph builder + leasing.")
    ap.add_argument("subcommand",
                    choices=["build", "validate-assignment", "lease", "heartbeat", "complete", "release", "status"])
    ap.add_argument("package_id", nargs="?", help="package id (lease/heartbeat/complete/release/status)")
    ap.add_argument("worker", nargs="?", help="worker id (lease)")
    ap.add_argument("--mas", help="MAS json (build)")
    ap.add_argument("--manifest", help="ownership manifest json (build)")
    ap.add_argument("--base", help="design dir the path_globs resolve against (build)")
    ap.add_argument("--assignment", default=None,
                    help="contract worker's judged module→unit assignment json (build; Gap-B seam)")
    ap.add_argument("--design-name", default=None)
    ap.add_argument("--out-dir", default=None,
                    help="work_packages dir (default: <base>/rtl/work_packages)")
    ap.add_argument("--events", default=None, help="events.jsonl path (leasing)")
    ap.add_argument("--flow-id", default="", help="flow id for emitted events")
    args = ap.parse_args()

    if args.subcommand == "build":
        for req in ("mas", "manifest", "base"):
            if not getattr(args, req):
                ap.error(f"build requires --{req}")
        base = Path(args.base)
        out_dir = Path(args.out_dir) if args.out_dir else base / "rtl" / "work_packages"
        mas_path, manifest_path = Path(args.mas), Path(args.manifest)
        if not mas_path.is_file():
            print(json.dumps({"typed_status": "tool_error", "error": f"MAS not found: {mas_path}"}, indent=2))
            return 2
        if not manifest_path.is_file():
            print(json.dumps({"typed_status": "tool_error", "error": f"manifest not found: {manifest_path}"}, indent=2))
            return 2
        try:
            result = build(mas_path, manifest_path, base, args.design_name, out_dir,
                           assignment_path=Path(args.assignment) if args.assignment else None)
        except Exception as exc:  # noqa: BLE001
            print(json.dumps({"typed_status": "tool_error", "error": str(exc)}, indent=2))
            return 2
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 0 if result.get("typed_status") == "pass" else 1

    if args.subcommand == "validate-assignment":
        for req in ("assignment", "manifest", "mas", "base"):
            if not getattr(args, req):
                ap.error(f"validate-assignment requires --{req}")
        try:
            result = validate_assignment(Path(args.assignment), Path(args.manifest),
                                         Path(args.mas), Path(args.base))
        except Exception as exc:  # noqa: BLE001
            print(json.dumps({"typed_status": "tool_error", "errors": [str(exc)]}, indent=2))
            return 2
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 0 if result.get("typed_status") == "pass" else 1

    # leasing subcommands need out-dir + package_id
    if not args.package_id:
        ap.error(f"{args.subcommand} requires a package_id")
    if not args.out_dir and not args.base:
        ap.error(f"{args.subcommand} requires --out-dir or --base")
    out_dir = Path(args.out_dir) if args.out_dir else Path(args.base) / "rtl" / "work_packages"
    events_path = Path(args.events) if args.events else out_dir.parent / "events.jsonl"

    if args.subcommand == "lease":
        if not args.worker:
            ap.error("lease requires a worker id")
        r = lease(out_dir, args.package_id, args.worker, events_path, args.flow_id)
    elif args.subcommand == "heartbeat":
        r = heartbeat(out_dir, args.package_id, events_path, args.flow_id)
    elif args.subcommand == "complete":
        r = complete(out_dir, args.package_id, events_path, args.flow_id)
    elif args.subcommand == "release":
        r = release(out_dir, args.package_id, events_path, args.flow_id)
    else:  # status
        r = status(out_dir, args.package_id)
    print(json.dumps(r, indent=2, ensure_ascii=False))
    return 0 if r.get("typed_status") == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
