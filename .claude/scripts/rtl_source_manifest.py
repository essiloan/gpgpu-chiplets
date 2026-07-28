#!/home/s8/Babel/.venv/bin/python
"""rtl_source_manifest.py — enumerate + hash RTL sources, tag ownership, detect collisions.

Walks the ownership manifest's path_globs, collects every source file (.v/.sv), sha256s each,
tags it with its owning set_id + permission, and emits designs/<name>/rtl/source_manifest.json.

Reuses the SystemVerilog module-scan logic from bb-find-module-deps (run_filelist.py, which
imports sv_module_regex) — it is IMPORTED, not reimplemented — to find:
  duplicate_modules[]   a module name defined in 2+ files (hard collision for synthesis)
  unresolved_modules[]  a module instantiated but defined in no enumerated file

Subcommands:
  build   enumerate -> hash -> emit source_manifest.json (atomic write)
  verify  re-hash the current tree vs a prior manifest -> drift report (added/removed/changed)

Fail-closed typed_status: pass | fail | tool_error | not_run | partial | unknown.
"""
from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

# scripts/ -> .claude/ -> HARNESS_ROOT
_HERE = Path(__file__).resolve()
HARNESS_ROOT = _HERE.parents[2]
SCHEMA_DIR = _HERE.parents[1] / "schemas"

# Reuse the shared SV module-scan helpers (import, do NOT reimplement).
_FIND_DEPS_SCRIPTS = _HERE.parents[1] / "skills" / "bb-find-module-deps" / "scripts"
_FIND_DEPS_LIB = _HERE.parents[1] / "skills" / "bb-find-module-deps" / "lib"
sys.path.insert(0, str(_FIND_DEPS_SCRIPTS))
sys.path.insert(0, str(_FIND_DEPS_LIB))
from sv_module_regex import extract_modules, extract_instantiations  # noqa: E402

# ownership authority (sibling module) for set_id/permission tagging
sys.path.insert(0, str(_HERE.parent))
import rtl_ownership  # noqa: E402

SV_SUFFIXES = (".v", ".sv", ".svh", ".vh")


# --------------------------------------------------------------------------- #
# atomic write (flock + fsync + os.replace)
# --------------------------------------------------------------------------- #
def _atomic_write_json(target: Path, payload: dict) -> None:
    """Write JSON atomically: exclusive lock on a sidecar, fsync, then os.replace."""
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


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


# --------------------------------------------------------------------------- #
# enumeration
# --------------------------------------------------------------------------- #
def _enumerate_sources(manifest: dict, base: Path) -> list[dict]:
    """Every source file under any partition glob, tagged with its owning set.

    A file matched by several sets is tagged with the most specific one (classify's
    longest-literal-prefix rule). Deduplicated by resolved path.
    """
    seen: dict[str, dict] = {}
    for s in manifest.get("source_sets", []):
        glob = s.get("path_glob", "")
        rx = rtl_ownership._glob_to_regex(glob)
        if not base.is_dir():
            continue
        for p in sorted(base.rglob("*")):
            if not p.is_file() or p.suffix not in SV_SUFFIXES:
                continue
            rel = p.relative_to(base).as_posix()
            if not rx.match(rel):
                continue
            # tag with the MOST SPECIFIC set via classify (handles overlap deterministically).
            # Pass the design-relative rel (globs resolve against base, not cwd); base="." keeps
            # _norm_rel from re-interpreting an already-relative path.
            c = rtl_ownership.classify(manifest, rel, Path("."))
            key = p.resolve().as_posix()
            seen[key] = {
                "path": rel,
                "set_id": c["set_id"],
                "permission": c["permission"],
                "sha256": _sha256_file(p),
                "bytes": p.stat().st_size,
            }
    return [seen[k] for k in sorted(seen)]


def _scan_modules(base: Path, files: list[dict]) -> tuple[list, list]:
    """Reuse sv_module_regex to find duplicate + unresolved modules across the file set.

    Only compilable sources (.v/.sv) participate in module scanning; headers (.svh/.vh) are
    enumerated + hashed but skipped for module definitions.
    """
    module_definitions: dict[str, list[str]] = {}
    module_to_file: dict[str, str] = {}
    file_instances: dict[str, set] = {}
    for entry in files:
        rel = entry["path"]
        if not rel.endswith((".v", ".sv")):
            continue
        src = (base / rel).read_text(errors="replace")
        for m in extract_modules(src):
            name = m.get("name")
            if not name:
                continue
            module_definitions.setdefault(name, [])
            if rel not in module_definitions[name]:
                module_definitions[name].append(rel)
            module_to_file.setdefault(name, rel)
        file_instances[rel] = {
            i["module"] for i in extract_instantiations(src) if i.get("module")
        }

    duplicate_modules = [
        {"module": name, "files": sorted(defs)}
        for name, defs in sorted(module_definitions.items())
        if len(defs) > 1
    ]

    unresolved: dict[str, list[str]] = {}
    for rel, insts in file_instances.items():
        for inst_mod in sorted(insts):
            if inst_mod not in module_to_file:
                unresolved.setdefault(inst_mod, [])
                if rel not in unresolved[inst_mod]:
                    unresolved[inst_mod].append(rel)
    unresolved_modules = [
        {"module": name, "instantiated_in": sorted(where)}
        for name, where in sorted(unresolved.items())
    ]
    return duplicate_modules, unresolved_modules


# --------------------------------------------------------------------------- #
# build / verify
# --------------------------------------------------------------------------- #
def build(manifest_path: Path, base: Path, design_name: str, out_path: Path) -> dict:
    manifest = rtl_ownership.load_manifest(manifest_path)
    files = _enumerate_sources(manifest, base)
    duplicate_modules, unresolved_modules = _scan_modules(base, files)
    if duplicate_modules:
        status = "fail"  # a duplicate module name is a hard synthesis collision
    elif unresolved_modules:
        status = "partial"  # unresolved instances may be primitives/CBB — surfaced, non-fatal
    else:
        status = "pass"
    payload = {
        "schema_version": "1.0",
        "design_name": design_name or manifest.get("design_name"),
        "manifest_id": manifest.get("manifest_id"),
        "base": base.as_posix(),
        "typed_status": status,
        "file_count": len(files),
        "files": files,
        "duplicate_modules": duplicate_modules,
        "unresolved_modules": unresolved_modules,
    }
    _atomic_write_json(out_path, payload)
    return payload


def verify(prior_path: Path, base: Path) -> dict:
    """Re-hash the on-disk tree vs a prior manifest -> drift report."""
    if not prior_path.is_file():
        return {"typed_status": "tool_error", "error": f"prior manifest not found: {prior_path}"}
    try:
        prior = json.loads(prior_path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        return {"typed_status": "tool_error", "error": f"cannot parse prior manifest: {exc}"}

    prior_files = {e["path"]: e for e in prior.get("files", [])}
    added, removed, changed, unchanged = [], [], [], []
    current: dict[str, str] = {}
    for rel, entry in prior_files.items():
        fpath = base / rel
        if not fpath.is_file():
            removed.append(rel)
            continue
        cur_sha = _sha256_file(fpath)
        current[rel] = cur_sha
        if cur_sha != entry.get("sha256"):
            changed.append({"path": rel, "prior_sha256": entry.get("sha256"),
                            "current_sha256": cur_sha})
        else:
            unchanged.append(rel)
    # detect files that now exist under known globs but weren't in the prior manifest
    manifest_id = prior.get("manifest_id")
    added = _detect_added(prior, base, prior_files)
    drift = bool(added or removed or changed)
    return {
        "typed_status": "fail" if drift else "pass",
        "manifest_id": manifest_id,
        "drift": drift,
        "added": sorted(added),
        "removed": sorted(removed),
        "changed": sorted(changed, key=lambda c: c["path"]),
        "unchanged_count": len(unchanged),
    }


def _detect_added(prior: dict, base: Path, prior_files: dict) -> list[str]:
    """Files present on disk under any prior-recorded glob that the prior manifest lacked.

    Uses the prior manifest's own set globs so verify needs no separate ownership manifest.
    """
    # derive directory prefixes actually recorded, then rescan those dirs for new sources
    known_dirs = sorted({str(Path(rel).parent) for rel in prior_files})
    added = []
    for d in known_dirs:
        dpath = base / d
        if not dpath.is_dir():
            continue
        for p in sorted(dpath.iterdir()):
            if p.is_file() and p.suffix in SV_SUFFIXES:
                rel = p.relative_to(base).as_posix()
                if rel not in prior_files:
                    added.append(rel)
    return added


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def main() -> int:
    ap = argparse.ArgumentParser(description="RTL source manifest builder/verifier.")
    ap.add_argument("subcommand", choices=["build", "verify"])
    ap.add_argument("--manifest", help="ownership manifest JSON (build)")
    ap.add_argument("--base", required=True, help="design dir the path_globs resolve against")
    ap.add_argument("--design-name", default=None)
    ap.add_argument("--out", default=None, help="output manifest path (default: <base>/rtl/source_manifest.json)")
    ap.add_argument("--prior", default=None, help="prior source_manifest.json (verify)")
    args = ap.parse_args()

    base = Path(args.base)

    if args.subcommand == "build":
        if not args.manifest:
            ap.error("build requires --manifest")
        manifest_path = Path(args.manifest)
        if not manifest_path.is_file():
            print(json.dumps({"typed_status": "tool_error",
                              "error": f"manifest not found: {manifest_path}"}, indent=2))
            return 2
        out_path = Path(args.out) if args.out else base / "rtl" / "source_manifest.json"
        try:
            result = build(manifest_path, base, args.design_name, out_path)
        except Exception as exc:  # noqa: BLE001
            print(json.dumps({"typed_status": "tool_error", "error": str(exc)}, indent=2))
            return 2
        result["out_path"] = out_path.as_posix()
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 0 if result["typed_status"] in ("pass", "partial") else 1

    # verify
    prior = Path(args.prior) if args.prior else base / "rtl" / "source_manifest.json"
    result = verify(prior, base)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    if result["typed_status"] == "tool_error":
        return 2
    return 0 if result["typed_status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
