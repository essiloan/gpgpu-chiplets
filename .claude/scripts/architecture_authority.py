#!/home/s8/Babel/.venv/bin/python
"""architecture_authority.py — canonical authority-registry writer + uniqueness checker.

Implements the machine form of plan §4.2: every fact-class has EXACTLY ONE canonical
authority; derived views (markdown, RDL renders, SV skeletons, SVA templates) must be
generated from — never hand-authored beside — the authority. This script is the SOLE
writer of designs/<name>/architecture/authority_registry.yaml (+ a validated JSON
projection). It:

  * builds/updates the registry from entry records,
  * computes the content-addressed authority_set_id (sha256 over the sorted entry set),
  * refreshes each entry's authority_digest from the on-disk authority source,
  * FAIL-CLOSED enforces one-owner-per-fact-class (REGISTRY_DUPLICATE_AUTHORITY) and
    one-package-per-authority is checked at fan-in, not here (a package may own many keys).

The H4 static gate AC-G01 (authority uniqueness) + drift check consume this. Registry
mutation goes ONLY through here so two workers never race the authority file.

YAML is written when PyYAML is importable; the JSON projection (.json) is always written
and is the validated source of truth (avoids a hard PyYAML dependency in the spine).
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

SCHEMA_NAME = "architecture_authority_registry.schema.json"


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / SCHEMA_NAME).is_file():
            return anc
    return Path.cwd()


def _schema_path() -> Path:
    return _harness_root() / ".claude" / "schemas" / SCHEMA_NAME


def _validate(registry: dict) -> None:
    import jsonschema
    sp = _schema_path()
    if not sp.is_file():
        raise SystemExit(f"schema not found: {sp}")
    jsonschema.Draft7Validator(json.loads(sp.read_text())).validate(registry)


def _sha_file(path: Path) -> "str | None":
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def compute_authority_set_id(entries: "list[dict]") -> str:
    """Content-addressed id over the sorted (fact_class, authority_path, authority_digest,
    evidence_class, owner_package_id) tuples. Deterministic + order-independent."""
    key = sorted([
        [e.get("fact_class"), e.get("authority_path"), e.get("authority_digest"),
         e.get("evidence_class"), e.get("owner_package_id")]
        for e in entries
    ], key=lambda x: (x[0] or "", x[1] or ""))
    body = json.dumps(key, sort_keys=True, ensure_ascii=False)
    return "auth-" + hashlib.sha256(body.encode()).hexdigest()[:24]


def _registry_paths(root: "str | Path", design: str) -> "tuple[Path, Path]":
    base = Path(root) / "designs" / design / "architecture"
    return base / "authority_registry.yaml", base / "authority_registry.json"


def check_uniqueness(entries: "list[dict]") -> "list[str]":
    """Return a list of violation strings. Empty = the one-owner-per-fact-class invariant
    holds. A duplicate fact_class = REGISTRY_DUPLICATE_AUTHORITY (plan §4.2)."""
    violations = []
    seen: "dict[str, str]" = {}
    for e in entries:
        fc = e.get("fact_class")
        ap = e.get("authority_path")
        if fc in seen:
            violations.append(
                f"REGISTRY_DUPLICATE_AUTHORITY: fact_class={fc} owned by both "
                f"{seen[fc]!r} and {ap!r}")
        else:
            seen[fc] = ap
    return violations


def build_registry(root: "str | Path", design: str, entries: "list[dict]",
                   *, refresh_digests: bool = True) -> dict:
    """Assemble a validated registry from entry records. Fail-closed on a duplicate
    fact_class. When refresh_digests, each entry's authority_digest is recomputed from the
    on-disk authority source (relative to root)."""
    violations = check_uniqueness(entries)
    if violations:
        raise SystemExit("; ".join(violations))
    norm = []
    for e in entries:
        e = dict(e)
        if refresh_digests and e.get("authority_path"):
            ap = Path(root) / e["authority_path"]
            dig = _sha_file(ap)
            if dig is not None:
                e["authority_digest"] = dig
        norm.append(e)
    registry = {
        "schema_version": "1.0",
        "design_name": design,
        "authority_set_id": compute_authority_set_id(norm),
        "entries": norm,
    }
    _validate(registry)
    return registry


def _write_registry(root: "str | Path", design: str, registry: dict) -> dict:
    yaml_path, json_path = _registry_paths(root, design)
    json_path.parent.mkdir(parents=True, exist_ok=True)
    json_path.write_text(json.dumps(registry, indent=2, ensure_ascii=False))
    wrote_yaml = False
    try:
        import yaml  # optional
        yaml_path.write_text(yaml.safe_dump(registry, sort_keys=False, allow_unicode=True))
        wrote_yaml = True
    except ImportError:
        pass
    return {"json_path": str(json_path), "yaml_path": str(yaml_path) if wrote_yaml else None,
            "authority_set_id": registry["authority_set_id"], "entry_count": len(registry["entries"])}


def load_registry(root: "str | Path", design: str) -> "dict | None":
    _yaml_path, json_path = _registry_paths(root, design)
    if json_path.is_file():
        return json.loads(json_path.read_text())
    return None


def check_drift(root: "str | Path", design: str) -> dict:
    """Re-hash each authority source and compare against the recorded authority_digest.
    A mismatch = the authority changed since registration (freshness signal for the H4 gate
    + change-impact). Returns {drifted:[], missing:[], ok:bool}."""
    reg = load_registry(root, design)
    if reg is None:
        return {"ok": False, "reason": "REGISTRY_NOT_FOUND", "drifted": [], "missing": []}
    drifted, missing = [], []
    for e in reg.get("entries", []):
        ap = e.get("authority_path")
        recorded = e.get("authority_digest")
        actual = _sha_file(Path(root) / ap) if ap else None
        if actual is None:
            missing.append(ap)
        elif recorded is not None and actual != recorded:
            drifted.append({"authority_path": ap, "recorded": recorded, "actual": actual})
    return {"ok": (not drifted and not missing), "drifted": drifted, "missing": missing,
            "authority_set_id": reg.get("authority_set_id")}


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture authority registry writer + checker.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="build/overwrite the registry from an entries JSON file")
    b.add_argument("--entries-json", required=True,
                   help="path to a JSON array of authority entries")
    b.add_argument("--no-refresh-digests", action="store_true",
                   help="do not recompute authority_digest from on-disk sources")

    sub.add_parser("show", help="print the current registry")

    c = sub.add_parser("check", help="check one-owner uniqueness of an entries JSON (no write)")
    c.add_argument("--entries-json", required=True)

    sub.add_parser("check-drift", help="re-hash authority sources vs recorded digests")

    args = ap.parse_args()

    if args.cmd == "build":
        try:
            entries = json.loads(Path(args.entries_json).read_text())
        except (json.JSONDecodeError, OSError) as e:
            print(json.dumps({"valid": False, "error": f"entries json unreadable: {e}"}))
            return 1
        if not isinstance(entries, list):
            print(json.dumps({"valid": False, "error": "entries json must be a JSON array"}))
            return 1
        try:
            reg = build_registry(args.root, args.design, entries,
                                 refresh_digests=not args.no_refresh_digests)
        except SystemExit as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        info = _write_registry(args.root, args.design, reg)
        print(json.dumps({"valid": True, "action": "build", **info}, indent=2))
        return 0

    if args.cmd == "show":
        reg = load_registry(args.root, args.design)
        if reg is None:
            print(json.dumps({"valid": False, "error": "REGISTRY_NOT_FOUND"}))
            return 1
        print(json.dumps(reg, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "check":
        try:
            entries = json.loads(Path(args.entries_json).read_text())
        except (json.JSONDecodeError, OSError) as e:
            print(json.dumps({"valid": False, "error": f"entries json unreadable: {e}"}))
            return 1
        violations = check_uniqueness(entries if isinstance(entries, list) else [])
        print(json.dumps({"valid": not violations, "violations": violations}, indent=2))
        return 0 if not violations else 1

    if args.cmd == "check-drift":
        r = check_drift(args.root, args.design)
        print(json.dumps(r, indent=2, ensure_ascii=False))
        return 0 if r.get("ok") else 1

    ap.error("specify build|show|check|check-drift")


if __name__ == "__main__":
    raise SystemExit(main())
