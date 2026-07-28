#!/home/s8/Babel/.venv/bin/python
"""rtl_ownership.py — read/validate the RTL ownership manifest + back the write-guard hook.

The ownership manifest (rtl_ownership_manifest.schema.json) is the frozen source-set
partition map: every region of the design tree is declared with a permission that says who
may write it and how its integrity is checked. This module is the deterministic authority the
Phase-E write-guard hook consults before allowing any file mutation by an RTL worker.

Permissions (schema enum):
  read-only-exact-digest  frozen; ANY byte change is a release block (frozen_gpgpu_core)
  authorized-write        an owning worker may modify (authorized_dram)
  scoped-write            new generated files within scope (generated_integration)
  read-only-reuse         instantiate but do not edit (reused_cbb)
  read-only               consume only (architecture / mas)
  run-time-read-only      harness runtime, never edited by the design flow (.claude/**)

Fail-closed: a path matching NO source set is FORBIDDEN, not allowed.

Subcommands:
  validate     manifest legal (schema) + on-disk digests match for read-only-exact-digest sets
  classify     print set_id + permission for a path (fail-closed: unknown -> forbidden)
  check-write  exit 0 if the path is writable, non-zero + reason if forbidden
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path

# scripts/ -> .claude/ -> HARNESS_ROOT
_HERE = Path(__file__).resolve()
HARNESS_ROOT = _HERE.parents[2]
SCHEMA_DIR = _HERE.parents[1] / "schemas"
OWNERSHIP_SCHEMA = SCHEMA_DIR / "rtl_ownership_manifest.schema.json"

WRITABLE_PERMISSIONS = {"authorized-write", "scoped-write"}


# --------------------------------------------------------------------------- #
# glob matching
# --------------------------------------------------------------------------- #
def _glob_to_regex(glob: str) -> re.Pattern:
    """Translate a manifest path_glob (POSIX-style, supports ``**``) into a regex.

    ``**`` matches any characters including ``/``; ``*`` matches any run of non-``/``
    characters; ``?`` matches a single non-``/`` character. Anchored at both ends.
    """
    g = glob.strip().replace("\\", "/")
    out = ["^"]
    i = 0
    while i < len(g):
        c = g[i]
        if c == "*":
            if g[i + 1 : i + 2] == "*":
                out.append(".*")  # ** — cross directory boundaries
                i += 2
                # swallow a trailing slash after ** so rtl/** matches rtl/ itself
                if g[i : i + 1] == "/":
                    i += 1
                continue
            out.append("[^/]*")
            i += 1
            continue
        if c == "?":
            out.append("[^/]")
        else:
            out.append(re.escape(c))
        i += 1
    out.append("$")
    return re.compile("".join(out))


def _norm_rel(path: str, base: Path) -> str:
    """Normalize *path* to a base-relative POSIX string (best-effort, no resolve of base)."""
    p = Path(path)
    if p.is_absolute():
        try:
            p = p.resolve().relative_to(base.resolve())
        except ValueError:
            # absolute path outside base: keep resolved absolute for a no-match (fail-closed)
            return p.resolve().as_posix()
    return p.as_posix()


# --------------------------------------------------------------------------- #
# manifest load + schema validation
# --------------------------------------------------------------------------- #
def _load_json(path: Path) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def load_manifest(manifest_path: str | Path) -> dict:
    return _load_json(Path(manifest_path))


def schema_errors(manifest: dict) -> list[str]:
    """Return a list of schema violation strings (empty = legal). Fail-closed on any error."""
    try:
        from jsonschema import Draft7Validator
    except Exception as exc:  # noqa: BLE001
        return [f"jsonschema unavailable: {exc}"]
    try:
        schema = _load_json(OWNERSHIP_SCHEMA)
    except Exception as exc:  # noqa: BLE001
        return [f"cannot load ownership schema {OWNERSHIP_SCHEMA}: {exc}"]
    validator = Draft7Validator(schema)
    return [
        f"{'/'.join(str(p) for p in e.path) or '<root>'}: {e.message}"
        for e in sorted(validator.iter_errors(manifest), key=lambda e: list(e.path))
    ]


# --------------------------------------------------------------------------- #
# classification
# --------------------------------------------------------------------------- #
def _literal_prefix_len(glob: str) -> int:
    """Length of the leading run before the first wildcard — a specificity score."""
    m = re.search(r"[*?\[]", glob)
    return len(glob) if m is None else m.start()


def classify(manifest: dict, path: str, base: Path) -> dict:
    """Return {matched, set_id, permission, path_glob, rel} for *path*.

    When several sets match, the most specific (longest literal prefix, then longest glob)
    wins. Fail-closed: no match -> matched=False, permission=None.
    """
    rel = _norm_rel(path, base)
    candidates = []
    for s in manifest.get("source_sets", []):
        glob = s.get("path_glob", "")
        if _glob_to_regex(glob).match(rel):
            candidates.append(s)
    if not candidates:
        return {"matched": False, "set_id": None, "permission": None,
                "path_glob": None, "rel": rel}
    best = max(candidates, key=lambda s: (_literal_prefix_len(s.get("path_glob", "")),
                                          len(s.get("path_glob", ""))))
    return {"matched": True, "set_id": best.get("set_id"),
            "permission": best.get("permission"), "path_glob": best.get("path_glob"),
            "rel": rel}


def check_write(manifest: dict, path: str, base: Path) -> dict:
    """Decide whether *path* is writable. Fail-closed: unknown path -> forbidden."""
    c = classify(manifest, path, base)
    if not c["matched"]:
        return {"writable": False, "reason": "no source set matches path (fail-closed)", **c}
    if c["permission"] in WRITABLE_PERMISSIONS:
        return {"writable": True, "reason": "", **c}
    return {"writable": False,
            "reason": f"permission '{c['permission']}' is not writable "
                      f"(set '{c['set_id']}')", **c}


# --------------------------------------------------------------------------- #
# digest verification (read-only-exact-digest sets)
# --------------------------------------------------------------------------- #
def _iter_set_files(base: Path, glob: str) -> list[Path]:
    """All existing regular files under *base* matching *glob* (sorted, deterministic)."""
    rx = _glob_to_regex(glob)
    out = []
    if not base.is_dir():
        return out
    for p in sorted(base.rglob("*")):
        if p.is_file() and rx.match(p.relative_to(base).as_posix()):
            out.append(p)
    return out


def partition_digest(base: Path, glob: str) -> str:
    """Deterministic aggregate sha256 of a partition.

    Hash of the sorted ``<rel>\\0<sha256(content)>\\n`` lines — order-stable and sensitive
    to any content, addition, or removal within the partition.
    """
    h = hashlib.sha256()
    for p in _iter_set_files(base, glob):
        rel = p.relative_to(base).as_posix()
        fh = hashlib.sha256(p.read_bytes()).hexdigest()
        h.update(rel.encode("utf-8"))
        h.update(b"\0")
        h.update(fh.encode("ascii"))
        h.update(b"\n")
    return h.hexdigest()


def validate(manifest: dict, base: Path) -> dict:
    """Full manifest validation: schema legality + digest match for frozen sets."""
    errors = schema_errors(manifest)
    digest_results = []
    if not errors:  # only meaningful once the manifest is structurally legal
        for s in manifest.get("source_sets", []):
            if s.get("permission") != "read-only-exact-digest":
                continue
            expected = s.get("expected_digest")
            actual = partition_digest(base, s.get("path_glob", ""))
            match = expected is not None and expected == actual
            digest_results.append({
                "set_id": s.get("set_id"), "path_glob": s.get("path_glob"),
                "expected_digest": expected, "actual_digest": actual, "match": match,
                "note": None if expected is not None else "no expected_digest recorded",
            })
    digest_ok = all(d["match"] for d in digest_results)
    if errors:
        status = "fail"
    elif not digest_ok:
        status = "fail"
    else:
        status = "pass"
    return {"typed_status": status, "schema_errors": errors,
            "digest_results": digest_results,
            "manifest_id": manifest.get("manifest_id"),
            "design_name": manifest.get("design_name")}


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def _default_base(manifest_path: Path) -> Path:
    """path_globs (rtl/gpgpu/**, mas/**, ...) resolve against the design dir.

    Default base = the manifest's parent directory. For a manifest at
    designs/<name>/rtl/ownership_manifest.json whose globs start ``rtl/`` the caller should
    pass --base designs/<name>; we default to the manifest's directory and let --base override.
    """
    return manifest_path.parent


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL ownership manifest authority (validate/classify/check-write).")
    ap.add_argument("subcommand", choices=["validate", "classify", "check-write"])
    ap.add_argument("path", nargs="?", help="path to classify / check-write")
    ap.add_argument("--manifest", required=True, help="ownership manifest JSON")
    ap.add_argument("--base", default=None,
                    help="directory the path_globs resolve against (default: manifest's dir)")
    args = ap.parse_args()

    manifest_path = Path(args.manifest)
    if not manifest_path.is_file():
        print(json.dumps({"typed_status": "tool_error",
                          "error": f"manifest not found: {manifest_path}"}, indent=2))
        return 2
    try:
        manifest = load_manifest(manifest_path)
    except Exception as exc:  # noqa: BLE001
        print(json.dumps({"typed_status": "tool_error",
                          "error": f"cannot parse manifest: {exc}"}, indent=2))
        return 2
    base = Path(args.base) if args.base else _default_base(manifest_path)

    if args.subcommand == "validate":
        result = validate(manifest, base)
        print(json.dumps(result, indent=2))
        return 0 if result["typed_status"] == "pass" else 1

    if not args.path:
        ap.error(f"{args.subcommand} requires a path argument")

    if args.subcommand == "classify":
        c = classify(manifest, args.path, base)
        print(json.dumps(c, indent=2))
        return 0 if c["matched"] else 1

    # check-write
    r = check_write(manifest, args.path, base)
    print(json.dumps(r, indent=2))
    return 0 if r["writable"] else 3


if __name__ == "__main__":
    raise SystemExit(main())
