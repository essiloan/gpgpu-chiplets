#!/home/s8/Babel/.venv/bin/python
"""architecture_workgraph.py — build + validate the architecture work-package DAG.

From a set of architecture_work_package records (authored by the contract stage in H2+),
this spine tool:
  * validates each package against architecture_work_package.schema.json (fail-closed),
  * checks the DAG: every depends_on resolves, there is no cycle, and packages that share a
    concurrency_group have DISJOINT allowed_write_paths (a shared write path in one group is
    a WRITE_SCOPE_CONFLICT — the coordinator must serialize or re-partition),
  * checks canonical-authority ownership is single-writer across packages (two packages
    claiming the same authority key = AUTHORITY_OWNERSHIP_CONFLICT, plan §4.2),
  * computes the leasable frontier (packages whose deps are all completed),
  * persists the package set to designs/<name>/architecture/work_packages/<id>.json +
    index.json (topological order), atomically.

This is the Phase-2 "work package" + DAG spine. The full flock-lease/heartbeat worker
machinery (mirroring rtl_workgraph leasing) is added in H2 when the workers land; here the
package STATUS is advanced atomically via set-status so a resumed coordinator recomputes the
frontier without session memory.

Subcommands: build | check | frontier | set-status | lease | complete | release |
             check-write | status
Fail-closed: any schema/DAG/ownership violation → non-zero exit + typed reasons.

check-write is the runtime write-scope authority consumed by
bb-hook-architect-write-scope.sh (mirrors rtl_ownership.py check-write):
  * canonical COMPAT paths (PRD.md / arch_spec/ / mas/) are release-promotion-only — a direct
    Write/Edit is refused (plan §7.4: "兼容路径只能由 release promotion 更新");
  * deterministic-script-owned artifacts under architecture/ (state, journal, work_packages,
    candidates, releases, authority_registry, retrieval_manifest) must be produced by the
    approved scripts, never hand-written (plan "never hand-authored JSON");
  * worker-authorable content areas (contracts/, generated/, reports/, evidence/) and any
    declared package allowed_write_paths are WRITABLE;
  * when the new flow is NOT yet live for the design (no architecture_flow_state.json) the
    check fails OPEN (legacy bb-prd/bb-arch/bb-mas shadow window, plan §26.6) — enforcement
    bites only once the coordinator has run architecture_state.py init.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

_HERE = Path(__file__).resolve()
SCHEMA_DIR = _HERE.parents[1] / "schemas"
WORK_PACKAGE_SCHEMA = SCHEMA_DIR / "architecture_work_package.schema.json"
EVENT_JOURNAL = _HERE.parent / "architecture_event_journal.py"
# The interpreter running this spine script (the resolved BB_CAD_PYTHON venv when invoked per
# CLAUDE.md). Never hardcode an absolute venv path — mirrors promote_architecture_candidate.py.
PYTHON = sys.executable

TERMINAL_OK = {"completed"}


def _wp_dir(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "work_packages"


def _events_path(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "events.jsonl"


def _atomic_write_json(target: Path, payload: dict) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    lock_path = target.with_suffix(target.suffix + ".lock")
    with open(lock_path, "w") as lf:
        fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
        fd, tmp = tempfile.mkstemp(dir=str(target.parent), prefix=target.name + ".", suffix=".tmp")
        try:
            with os.fdopen(fd, "w") as f:
                f.write(json.dumps(payload, indent=2, ensure_ascii=False))
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, target)
        finally:
            try:
                if os.path.exists(tmp):
                    os.unlink(tmp)
            except OSError:
                pass


def _load_schema_validator():
    import jsonschema
    return jsonschema.Draft7Validator(json.loads(WORK_PACKAGE_SCHEMA.read_text()))


def validate_packages(packages: "list[dict]") -> "list[str]":
    """Schema-validate every package. Returns a list of violation strings (empty = clean)."""
    import jsonschema
    v = _load_schema_validator()
    errs = []
    for pkg in packages:
        pid = pkg.get("package_id", "?")
        try:
            v.validate(pkg)
        except jsonschema.ValidationError as e:
            errs.append(f"SCHEMA[{pid}]: {e.message} at {list(e.absolute_path)}")
    return errs


def _detect_cycle(pkgs_by_id: "dict[str, dict]") -> "list[str]":
    """Return a list describing a dependency cycle if one exists (DFS 3-color)."""
    WHITE, GRAY, BLACK = 0, 1, 2
    color = {pid: WHITE for pid in pkgs_by_id}
    stack: "list[str]" = []

    def visit(node: str) -> "list[str] | None":
        color[node] = GRAY
        stack.append(node)
        for dep in pkgs_by_id[node].get("depends_on", []) or []:
            if dep not in pkgs_by_id:
                continue  # unresolved dep handled separately
            if color[dep] == GRAY:
                i = stack.index(dep)
                return stack[i:] + [dep]
            if color[dep] == WHITE:
                c = visit(dep)
                if c:
                    return c
        color[node] = BLACK
        stack.pop()
        return None

    for pid in pkgs_by_id:
        if color[pid] == WHITE:
            cyc = visit(pid)
            if cyc:
                return cyc
    return []


def check_dag(packages: "list[dict]") -> dict:
    """Full DAG + write-scope + authority-ownership check. Returns
    {valid, reasons[], topo_order[], leasable[]}. Fail-closed on any violation."""
    reasons = []
    pkgs_by_id = {p.get("package_id"): p for p in packages if p.get("package_id")}

    if len(pkgs_by_id) != len(packages):
        reasons.append("DUPLICATE_PACKAGE_ID: package_id values must be unique")

    # 1. every depends_on resolves
    for p in packages:
        pid = p.get("package_id")
        for dep in p.get("depends_on", []) or []:
            if dep not in pkgs_by_id:
                reasons.append(f"UNRESOLVED_DEP[{pid}]: depends_on {dep!r} not in the package set")

    # 2. no cycle
    cyc = _detect_cycle(pkgs_by_id)
    if cyc:
        reasons.append("DEPENDENCY_CYCLE: " + " -> ".join(cyc))

    # 3. write-scope disjointness within a concurrency_group
    by_group: "dict[str, list[dict]]" = {}
    for p in packages:
        g = p.get("concurrency_group")
        if g:
            by_group.setdefault(g, []).append(p)
    for g, members in by_group.items():
        seen: "dict[str, str]" = {}
        for p in members:
            for wpath in p.get("allowed_write_paths", []) or []:
                if wpath in seen and seen[wpath] != p.get("package_id"):
                    reasons.append(
                        f"WRITE_SCOPE_CONFLICT[group={g}]: {wpath!r} claimed by both "
                        f"{seen[wpath]!r} and {p.get('package_id')!r}")
                else:
                    seen[wpath] = p.get("package_id")

    # 4. single-writer per canonical authority (plan §4.2) across ALL packages
    auth_owner: "dict[str, str]" = {}
    for p in packages:
        for auth in p.get("canonical_authority_ownership", []) or []:
            if auth in auth_owner and auth_owner[auth] != p.get("package_id"):
                reasons.append(
                    f"AUTHORITY_OWNERSHIP_CONFLICT: authority {auth!r} owned by both "
                    f"{auth_owner[auth]!r} and {p.get('package_id')!r}")
            else:
                auth_owner[auth] = p.get("package_id")

    topo = _topo_order(pkgs_by_id) if not cyc else []
    leasable = compute_frontier(packages)
    return {"valid": not reasons, "reasons": reasons, "topo_order": topo,
            "leasable": [p.get("package_id") for p in leasable]}


def _topo_order(pkgs_by_id: "dict[str, dict]") -> "list[str]":
    """Kahn topological order (leaves-first). Stable: ties broken by package_id."""
    indeg = {pid: 0 for pid in pkgs_by_id}
    for pid, p in pkgs_by_id.items():
        for dep in p.get("depends_on", []) or []:
            if dep in pkgs_by_id:
                indeg[pid] += 1
    ready = sorted([pid for pid, d in indeg.items() if d == 0])
    order = []
    while ready:
        n = ready.pop(0)
        order.append(n)
        for pid, p in pkgs_by_id.items():
            if n in (p.get("depends_on", []) or []):
                indeg[pid] -= 1
                if indeg[pid] == 0:
                    ready.append(pid)
        ready.sort()
    return order


def compute_frontier(packages: "list[dict]") -> "list[dict]":
    """Leasable packages: status pending/None AND every depends_on is completed."""
    status_by_id = {p.get("package_id"): (p.get("status") or "pending") for p in packages}
    out = []
    for p in packages:
        if (p.get("status") or "pending") not in ("pending",):
            continue
        deps = p.get("depends_on", []) or []
        if all(status_by_id.get(d) in TERMINAL_OK for d in deps):
            out.append(p)
    return out


def _load_all(root: "str | Path", design: str) -> "list[dict]":
    d = _wp_dir(root, design)
    if not d.is_dir():
        return []
    pkgs = []
    for p in sorted(d.glob("*.json")):
        if p.name == "index.json":
            continue
        try:
            pkgs.append(json.loads(p.read_text()))
        except json.JSONDecodeError:
            continue
    return pkgs


def _append_event(root: "str | Path", design: str, flow_id: str, event: str,
                  package_id: "str | None" = None, reason: "str | None" = None) -> None:
    """Best-effort event append (the persisted package status is the authority, not the
    journal). Never raises into the caller."""
    if not EVENT_JOURNAL.is_file():
        return
    cmd = [PYTHON, str(EVENT_JOURNAL), "--events", str(_events_path(root, design)),
           "--flow-id", flow_id, "append", "--event", event]
    if package_id:
        cmd += ["--work-package-id", package_id]
    if reason:
        cmd += ["--reason", reason]
    try:
        subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    except (subprocess.SubprocessError, OSError):
        pass


def build(root: "str | Path", design: str, packages: "list[dict]") -> dict:
    """Validate + DAG-check + persist the package set. Fail-closed: nothing is written when
    schema or DAG checks fail."""
    schema_errs = validate_packages(packages)
    if schema_errs:
        return {"valid": False, "phase": "schema", "reasons": schema_errs}
    dag = check_dag(packages)
    if not dag["valid"]:
        return {"valid": False, "phase": "dag", "reasons": dag["reasons"]}

    d = _wp_dir(root, design)
    for pkg in packages:
        _atomic_write_json(d / f"{pkg['package_id']}.json", pkg)
    index = {"design_name": design, "count": len(packages),
             "topo_order": dag["topo_order"], "leasable": dag["leasable"],
             "package_ids": sorted(p["package_id"] for p in packages)}
    _atomic_write_json(d / "index.json", index)
    return {"valid": True, "phase": "build", "count": len(packages), **index}


def set_status(root: "str | Path", design: str, package_id: str, status: str,
               *, flow_id: "str | None" = None, owner_worker: "str | None" = None) -> dict:
    """Atomically advance one package's status + recompute the frontier."""
    path = _wp_dir(root, design) / f"{package_id}.json"
    if not path.is_file():
        return {"valid": False, "error": f"PACKAGE_NOT_FOUND: {package_id}"}
    pkg = json.loads(path.read_text())
    pkg["status"] = status
    if owner_worker is not None:
        pkg["owner_worker"] = owner_worker
    _load_schema_validator().validate(pkg)
    _atomic_write_json(path, pkg)
    packages = _load_all(root, design)
    frontier = [p.get("package_id") for p in compute_frontier(packages)]
    idx_path = _wp_dir(root, design) / "index.json"
    if idx_path.is_file():
        idx = json.loads(idx_path.read_text())
        idx["leasable"] = frontier
        _atomic_write_json(idx_path, idx)
    if flow_id:
        ev = {"leased": "WORK_PACKAGE_LEASED", "completed": "WORK_PACKAGE_COMPLETED"}.get(status)
        if ev:
            _append_event(root, design, flow_id, ev, package_id=package_id)
    return {"valid": True, "package_id": package_id, "status": status, "leasable": frontier}


# ---------------------------------------------------------------------------
# Runtime write-scope authority (consumed by bb-hook-architect-write-scope.sh)
# ---------------------------------------------------------------------------

# Canonical compatibility paths (PRD.md / arch_spec/ / mas/) are matched inline in check_write
# as release-promotion-only; they are updated ONLY by release promotion, never a direct worker
# Write/Edit (plan §7.4 / §13.1).

# Deterministic-script-owned artifacts under architecture/: hand-writing them bypasses the
# spine (state machine, hash-chained journal, sealed candidate, fan-in). Produced only by the
# approved architecture_*.py / assemble / promote scripts.
_SCRIPT_OWNED_UNDER_ARCH = (
    "architecture_flow_state.json",
    "events.jsonl",
    "work_packages/",
    "candidates/",
    "releases/",
    "authority_registry.yaml",
    "authority_registry.json",
    "retrieval_manifest.json",
    "architecture_preflight.json",
)

# Areas a worker MAY author directly (module/system/prd contracts, generated derived views,
# per-stage reports, evidence). These are the data-plane the workers own.
_WORKER_AUTHORABLE_UNDER_ARCH = ("contracts/", "generated/", "reports/", "evidence/")


def _norm_rel(root: "str | Path", target: str) -> str:
    """Return target as a forward-slashed path relative to root when possible, else as-is."""
    try:
        return str(Path(target).resolve().relative_to(Path(root).resolve())).replace(os.sep, "/")
    except (ValueError, OSError):
        return str(target).replace(os.sep, "/")


def check_write(root: "str | Path", design: str, target: str) -> dict:
    """Decide whether a Write/Edit to `target` is permitted under the architecture write-scope
    contract. Returns {writable, reason, class}.

    Enforcement is DORMANT until the new architecture flow is live for this design (its
    architecture_flow_state.json exists) — this is the shadow-mode gate (plan §26.6): the legacy
    bb-prd/bb-arch/bb-mas skills that write PRD.md / arch_spec/ / mas/ directly must keep working
    until cutover, so a design without the new spine fails OPEN. Once the new coordinator has run
    `architecture_state.py init`, the full contract bites:
      * canonical compat paths (PRD.md / arch_spec/ / mas/) → release-promotion-only (refuse);
      * script-owned spine artifacts under architecture/ → refuse (produced by approved scripts);
      * worker-authorable areas (contracts/ generated/ reports/ evidence/) → allow;
      * a path in a declared package allowed_write_paths → allow;
      * anything else under architecture/ → refuse (ungranted).
    Mirrors rtl_ownership.py check-write (no manifest → allow; manifest present → authoritative)."""
    rel = _norm_rel(root, target)
    dz = f"designs/{design}/"

    # Shadow-mode gate: no new-flow state → legacy design → nothing to enforce → allow.
    state_file = Path(root) / "designs" / design / "architecture" / "architecture_flow_state.json"
    if not state_file.is_file():
        return {"writable": True, "class": "LEGACY_FLOW",
                "reason": "new architecture flow not initialized for this design; enforcement dormant"}

    # 1. Canonical compatibility paths — release-promotion-only, always refused for a direct write.
    if rel == f"{dz}PRD.md":
        return {"writable": False, "class": "COMPAT_PATH",
                "reason": f"{rel} is a canonical compat path (release-promotion-only, plan §7.4)"}
    if rel.startswith(f"{dz}arch_spec/") or rel.startswith(f"{dz}mas/"):
        return {"writable": False, "class": "COMPAT_PATH",
                "reason": f"{rel} is under a canonical compat tree (release-promotion-only, plan §7.4)"}

    # Only govern paths under this design's architecture/ working tree beyond this point.
    arch_prefix = f"{dz}architecture/"
    if not rel.startswith(arch_prefix):
        return {"writable": True, "class": "OUT_OF_SCOPE",
                "reason": "not a governed architecture path"}
    after = rel[len(arch_prefix):]

    # 2. Script-owned spine artifacts — never hand-written.
    for owned in _SCRIPT_OWNED_UNDER_ARCH:
        if after == owned or after.startswith(owned):
            return {"writable": False, "class": "SCRIPT_OWNED",
                    "reason": f"{rel} is produced by an approved architecture spine script, not a hand write"}

    # 3. Worker-authorable content areas → allow.
    for area in _WORKER_AUTHORABLE_UNDER_ARCH:
        if after.startswith(area):
            return {"writable": True, "class": "WORKER_AREA",
                    "reason": f"{rel} is inside a worker-authorable area ({area})"}

    # 4. Explicit package allowed_write_paths (the authoritative per-worker grant). These are
    #    relative to designs/<name>/ (mirrors the work-package schema).
    packages = _load_all(root, design)
    for p in packages:
        for wpath in p.get("allowed_write_paths", []) or []:
            full = f"{dz}{wpath.replace(os.sep, '/').rstrip('/')}"
            if rel == full or rel.startswith(full + "/"):
                return {"writable": True, "class": "PACKAGE_GRANT",
                        "reason": f"{rel} granted by package {p.get('package_id')!r} write-set {wpath!r}"}

    # 5. Under architecture/ but not in any authorable area or package grant → refuse.
    return {"writable": False, "class": "UNGRANTED",
            "reason": f"{rel} is under architecture/ but not in any worker-authorable area or "
                      f"declared package allowed_write_paths"}


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture work-package DAG builder + checker.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="validate + DAG-check + persist a package set (JSON array)")
    b.add_argument("--packages-json", required=True, help="path to a JSON array of packages")

    c = sub.add_parser("check", help="validate + DAG-check a package set without writing")
    c.add_argument("--packages-json", required=True)

    sub.add_parser("frontier", help="print the currently leasable package ids")
    sub.add_parser("status", help="print the persisted package set + index")

    ss = sub.add_parser("set-status", help="advance one package's status atomically")
    ss.add_argument("--package-id", required=True)
    ss.add_argument("--status", required=True,
                    choices=["pending", "leased", "in_progress", "completed", "blocked", "invalidated"])
    ss.add_argument("--flow-id", default=None)
    ss.add_argument("--owner-worker", default=None)

    ls = sub.add_parser("lease", help="lease one package to a worker (pending → leased)")
    ls.add_argument("--package-id", required=True)
    ls.add_argument("--owner-worker", required=True)
    ls.add_argument("--flow-id", default=None)

    cp = sub.add_parser("complete", help="mark one package completed + recompute frontier")
    cp.add_argument("--package-id", required=True)
    cp.add_argument("--flow-id", default=None)

    rl = sub.add_parser("release", help="release a lease back to pending (worker failed/aborted)")
    rl.add_argument("--package-id", required=True)
    rl.add_argument("--flow-id", default=None)

    cw = sub.add_parser("check-write", help="write-scope authority: may this path be written by a worker?")
    cw.add_argument("target", help="the Write/Edit target path")

    args = ap.parse_args()

    if args.cmd in ("build", "check"):
        try:
            packages = json.loads(Path(args.packages_json).read_text())
        except (json.JSONDecodeError, OSError) as e:
            print(json.dumps({"valid": False, "error": f"packages json unreadable: {e}"}))
            return 1
        if not isinstance(packages, list):
            print(json.dumps({"valid": False, "error": "packages json must be a JSON array"}))
            return 1
        if args.cmd == "check":
            errs = validate_packages(packages)
            if errs:
                print(json.dumps({"valid": False, "phase": "schema", "reasons": errs}, indent=2))
                return 1
            res = check_dag(packages)
            print(json.dumps(res, indent=2))
            return 0 if res["valid"] else 1
        res = build(args.root, args.design, packages)
        print(json.dumps(res, indent=2))
        return 0 if res["valid"] else 1

    if args.cmd == "frontier":
        packages = _load_all(args.root, args.design)
        print(json.dumps({"leasable": [p.get("package_id") for p in compute_frontier(packages)]},
                         indent=2))
        return 0

    if args.cmd == "status":
        packages = _load_all(args.root, args.design)
        idx_path = _wp_dir(args.root, args.design) / "index.json"
        idx = json.loads(idx_path.read_text()) if idx_path.is_file() else {}
        print(json.dumps({"count": len(packages), "index": idx,
                          "packages": [{"package_id": p.get("package_id"),
                                        "status": p.get("status") or "pending"} for p in packages]},
                         indent=2))
        return 0

    if args.cmd == "set-status":
        res = set_status(args.root, args.design, args.package_id, args.status,
                         flow_id=args.flow_id, owner_worker=args.owner_worker)
        print(json.dumps(res, indent=2))
        return 0 if res.get("valid") else 1

    if args.cmd == "lease":
        res = set_status(args.root, args.design, args.package_id, "leased",
                         flow_id=args.flow_id, owner_worker=args.owner_worker)
        print(json.dumps(res, indent=2))
        return 0 if res.get("valid") else 1

    if args.cmd == "complete":
        res = set_status(args.root, args.design, args.package_id, "completed", flow_id=args.flow_id)
        print(json.dumps(res, indent=2))
        return 0 if res.get("valid") else 1

    if args.cmd == "release":
        res = set_status(args.root, args.design, args.package_id, "pending", flow_id=args.flow_id,
                         owner_worker="")
        print(json.dumps(res, indent=2))
        return 0 if res.get("valid") else 1

    if args.cmd == "check-write":
        res = check_write(args.root, args.design, args.target)
        print(json.dumps(res, indent=2))
        return 0 if res.get("writable") else 1

    ap.error("specify build|check|frontier|status|set-status|lease|complete|release|check-write")


if __name__ == "__main__":
    raise SystemExit(main())
