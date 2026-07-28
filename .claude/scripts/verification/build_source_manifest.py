#!/home/s8/Babel/.venv/bin/python
"""build_source_manifest.py — expand a full verification source manifest (refactor plan §12.4).

The prior flow hashed a single `rtl_artifact.json` path and called it "the RTL identity"
(refactor plan §5.7). That cannot detect a changed .sv file, a flipped define, a new
include dir, or a swapped memory model — every one of which changes what the simulator
compiles. This module expands the ordered source set into a content-addressed manifest
that serves Xcelium / Jasper / Verilator from ONE description:

  - ordered file list + per-file sha256 (order is load order, preserved verbatim);
  - include dir realpaths (deduped, existence-checked);
  - defines / undefines;
  - top module;
  - parameter overrides;
  - generated-source producer + digest (never silently treated as hand-written source);
  - library mapping (logical lib -> files);
  - timescale policy;
  - blackbox / memory model list;
  - architecture freeze / ADR ids;
  - per-backend unsupported-file records (NEVER silently dropped — §12.4).

Fail-closed: a listed file that does not exist, an unreadable include dir, or an
unparseable input spec ⇒ valid=false with an explicit error. A missing file is recorded
with sha256=null AND surfaced in `errors`; it never produces a fabricated digest.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

# Backends this one manifest must serve. A file may be unsupported by a backend (e.g. a
# DPI .c file for Jasper, a UVM class for Verilator); that is recorded per-backend, never
# by dropping the file from the ordered list.
BACKENDS = ("xcelium", "jasper", "verilator", "icarus")


def _sha256(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _resolve(root: Path, p: str) -> Path:
    q = Path(p)
    return q if q.is_absolute() else (root / q)


def build_manifest(root: str | Path, spec: dict) -> dict:
    """Expand a source spec dict into the full manifest. `spec` keys (all optional except
    files+top): files[], include_dirs[], defines[], undefines[], top, parameters{},
    generated_sources[], library_map{}, timescale, blackbox_models[], adr_ids[],
    arch_freeze_id, backend_unsupported{backend:[file,...]}."""
    root = Path(root).resolve()
    errors: list[str] = []

    raw_files = spec.get("files") or []
    if not raw_files:
        errors.append("SOURCE_MANIFEST_EMPTY: no files listed")
    if not spec.get("top"):
        errors.append("SOURCE_MANIFEST_NO_TOP: top module not specified")

    files: list[dict] = []
    for order, rel in enumerate(raw_files):
        fp = _resolve(root, rel)
        sha = _sha256(fp)
        if sha is None:
            errors.append(f"SOURCE_FILE_MISSING: {rel}")
        files.append({
            "order": order,
            "path": str(rel),
            "realpath": str(fp),
            "sha256": sha,  # null when missing — NEVER fabricated
            "exists": sha is not None,
        })

    include_dirs: list[dict] = []
    for inc in (spec.get("include_dirs") or []):
        ip = _resolve(root, inc)
        ok = ip.is_dir()
        if not ok:
            errors.append(f"INCLUDE_DIR_MISSING: {inc}")
        include_dirs.append({"path": str(inc), "realpath": str(ip), "exists": ok})

    generated: list[dict] = []
    for g in (spec.get("generated_sources") or []):
        gp = _resolve(root, g.get("path", ""))
        sha = _sha256(gp)
        if sha is None:
            errors.append(f"GENERATED_SOURCE_MISSING: {g.get('path')}")
        generated.append({
            "path": g.get("path"), "realpath": str(gp), "sha256": sha,
            "producer": g.get("producer"), "producer_digest": g.get("producer_digest"),
            "exists": sha is not None,
        })

    # backend_unsupported must reference declared files only — a phantom entry is an error.
    declared = {f["path"] for f in files} | {g["path"] for g in generated}
    backend_unsupported: dict[str, list[str]] = {}
    for be, unsup in (spec.get("backend_unsupported") or {}).items():
        if be not in BACKENDS:
            errors.append(f"BACKEND_UNKNOWN: {be}")
        recorded = []
        for u in unsup:
            if u not in declared:
                errors.append(f"BACKEND_UNSUPPORTED_PHANTOM: {be} lists undeclared {u}")
            recorded.append(u)
        backend_unsupported[be] = recorded

    body = {
        "files": files,
        "include_dirs": include_dirs,
        "defines": sorted(spec.get("defines") or []),
        "undefines": sorted(spec.get("undefines") or []),
        "top": spec.get("top"),
        "parameters": spec.get("parameters") or {},
        "generated_sources": generated,
        "library_map": spec.get("library_map") or {},
        "timescale": spec.get("timescale"),
        "blackbox_models": sorted(spec.get("blackbox_models") or []),
        "arch_freeze_id": spec.get("arch_freeze_id"),
        "adr_ids": sorted(spec.get("adr_ids") or []),
        "backend_unsupported": backend_unsupported,
    }
    # Content digest over the semantic body only (not timestamps/errors) so an identical
    # source set yields an identical manifest_digest — this feeds rtl_candidate_id.
    manifest_digest = "src-" + hashlib.sha256(
        json.dumps(body, sort_keys=True).encode()
    ).hexdigest()

    valid = not errors
    return {
        "valid": valid,
        "schema_version": "1.0",
        "manifest_digest": manifest_digest,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "root": str(root),
        "errors": errors,
        **body,
    }


def _load_spec(args) -> dict:
    if args.spec_json:
        return json.loads(Path(args.spec_json).read_text())
    if args.spec_inline:
        return json.loads(args.spec_inline)
    # Build a minimal spec from repeatable CLI flags.
    return {
        "files": args.file,
        "include_dirs": args.incdir,
        "defines": args.define,
        "undefines": args.undefine,
        "top": args.top,
        "timescale": args.timescale,
        "arch_freeze_id": args.arch_freeze_id,
        "adr_ids": args.adr_id,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Expand a full verification source manifest (§12.4).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--spec-json", default=None, help="path to a JSON source spec")
    ap.add_argument("--spec-inline", default=None, help="inline JSON source spec string")
    ap.add_argument("--file", action="append", default=[], help="ordered source file (repeatable)")
    ap.add_argument("--incdir", action="append", default=[], help="include dir (repeatable)")
    ap.add_argument("--define", action="append", default=[], help="define (repeatable)")
    ap.add_argument("--undefine", action="append", default=[], help="undefine (repeatable)")
    ap.add_argument("--top", default=None)
    ap.add_argument("--timescale", default=None)
    ap.add_argument("--arch-freeze-id", default=None)
    ap.add_argument("--adr-id", action="append", default=[])
    ap.add_argument("--out", default=None, help="write manifest here (also printed to stdout)")
    args = ap.parse_args()

    try:
        spec = _load_spec(args)
    except (json.JSONDecodeError, OSError) as e:
        print(json.dumps({"valid": False, "error": f"SPEC_UNPARSEABLE: {e}"}))
        return 1

    manifest = build_manifest(args.root, spec)
    if args.out:
        outp = Path(args.out)
        outp.parent.mkdir(parents=True, exist_ok=True)
        outp.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(json.dumps(manifest, indent=2, ensure_ascii=False))
    return 0 if manifest["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
