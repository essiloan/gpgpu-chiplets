#!/home/s8/Babel/.venv/bin/python
"""architecture_review_manifest.py — build the review input manifest from a sealed candidate.

Plan §10.1/§10.2: the reviewer (bba-arch-review) must NOT glob the tree; the integrator/release
generates a machine-readable review_input_manifest.json that pins exactly which bytes the reviewer
reads. This tool projects a SEALED candidate (candidates/<id>/manifest.json — the byte-exact file
set) + the ACIR index (expected object counts + per-file object_ids + authority classification) into
architecture_review_input_manifest.json.

Determinism: files are enumerated from the sealed manifest (already sorted, byte-exact sha256), so the
output is deterministic across rebuilds of the same candidate; manifest_id is content-addressed over
(candidate_id + sorted (path, sha256) list).

Coverage: expected_object_counts comes from the ACIR (the reverse-discovery denominator, §3.1) so a
missing object is detectable. Large files get a section_index (§10.2 — coverage proven per section,
never a 3000-char truncation).

Verbs:
  build          — emit designs/<d>/architecture/reports/architecture_review_input_manifest.json
  coverage-check — given a review report, verify byte/section + object coverage against the manifest

Usage:
  $BB_CAD_PYTHON architecture_review_manifest.py --root . --design <d> build --candidate-id ARCH-C0001
  $BB_CAD_PYTHON architecture_review_manifest.py --root . --design <d> coverage-check \\
      --candidate-id ARCH-C0001 --review-report <path>
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

import architecture_contract_ir as acir  # noqa: E402  (sibling script, runtime sys.path)

SCHEMA_NAME = "architecture_review_input_manifest.schema.json"

# extension / path -> manifest file `type`
_TYPE_BY_SUFFIX = {
    ".md": "markdown", ".yaml": "yaml", ".yml": "yaml", ".json": "json",
    ".rdl": "rdl", ".sva": "sva-template", ".py": "python-model",
}
# a large file is section-indexed above this line count (§10.2)
_SECTION_CHUNK_LINES = 200


def _harness_root() -> Path:
    return Path(__file__).resolve().parents[2]


def _schema(name: str) -> dict:
    return json.loads((_harness_root() / ".claude" / "schemas" / name).read_text())


def _validate(rec: dict, schema_name: str) -> None:
    try:
        import jsonschema
    except ImportError:
        return
    jsonschema.Draft7Validator(_schema(schema_name)).validate(rec)


def _sha_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _sha_file(path: Path) -> "str | None":
    return acir._sha_file(path)


def _candidate_dir(root: "str | Path", design: str, candidate_id: str) -> Path:
    return (Path(root) / "designs" / design / "architecture" / "candidates" / candidate_id)


def _reports_dir(root: "str | Path", design: str) -> Path:
    d = Path(root) / "designs" / design / "architecture" / "reports"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _classify(path: str, sha_present: bool) -> "tuple[str, str, str | None]":
    """Return (type, classification, authority_status) for a sealed contract file.

    A candidate seals only the CANONICAL contract set (authority_registry / requirements / module
    contracts / connection graph / obligations), so authored/canonical is the default. Generated
    views are NOT sealed (they regenerate from the candidate), so we never see them here; the
    classification enum still carries generated/tombstone for manifests built off a live tree.
    """
    suffix = Path(path).suffix.lower()
    ftype = _TYPE_BY_SUFFIX.get(suffix, "other")
    if suffix == ".py":
        ftype = "python-gate" if ("gate" in path or "check" in path) else "python-model"
    if "interface" in path and suffix in (".sv", ".svh"):
        ftype = "sv-interface-skeleton"
    low = path.lower()
    if "tombstone" in low:
        return ftype, "tombstone", "tombstone"
    if "/generated/" in low:
        return ftype, "generated", "derived"
    return ftype, "authored", "canonical"


def _section_index(text: str) -> "list[dict]":
    """Chunk a large file into contiguous line sections so coverage is provable per section."""
    lines = text.splitlines()
    n = len(lines)
    if n <= _SECTION_CHUNK_LINES:
        return []
    out: "list[dict]" = []
    start = 1
    idx = 0
    while start <= n:
        end = min(start + _SECTION_CHUNK_LINES - 1, n)
        out.append({"section_id": f"S{idx:03d}", "start_line": start, "end_line": end})
        start = end + 1
        idx += 1
    return out


def _expected_counts(index: "dict | None") -> "dict[str, int]":
    """Project the expected object counts per class from the ACIR index (§3.1 denominator).

    The ACIR section records carry section_kind + object_ids; requirement/module/connection/
    obligation totals come straight from those. safety_counters/transactions are not their own
    section (they live inside module contracts) so they stay 0 here and are counted at review time
    against the module docs.
    """
    counts = {"requirements": 0, "modules": 0, "connections": 0, "authorities": 0,
              "obligations": 0, "safety_counters": 0, "transactions": 0}
    if not index:
        return counts
    by_kind = {"requirements": "requirements", "modules": "modules",
               "connections": "connections", "obligations": "obligations",
               "authority_registry": "authorities"}
    for sec in index.get("sections", []):
        cls = by_kind.get(sec.get("section_kind"))
        if cls:
            counts[cls] += len(sec.get("object_ids", []))
    return counts


def _file_object_ids(index: "dict | None", rel_source_path: str) -> "list[str]":
    """The object ids a given source file is expected to define, from the ACIR section records."""
    if not index:
        return []
    out: "list[str]" = []
    for sec in index.get("sections", []):
        sp = sec.get("source_path") or ""
        if sp.endswith(rel_source_path) or rel_source_path.endswith(sp):
            out.extend(sec.get("object_ids", []))
    return sorted(set(out))


def build(root: "str | Path", design: str, *, candidate_id: str,
          generated_by: str = "architecture_review_manifest.py",
          frozen_rtl_boundary_refs: "list[str] | None" = None) -> dict:
    """Project a sealed candidate + ACIR index into the review input manifest."""
    from datetime import datetime, timezone
    cdir = _candidate_dir(root, design, candidate_id)
    cmanifest_path = cdir / "manifest.json"
    if not cmanifest_path.is_file():
        raise SystemExit(f"REVIEW_MANIFEST_NO_CANDIDATE: {cmanifest_path} missing (seal first)")
    cmanifest = json.loads(cmanifest_path.read_text())
    if cmanifest.get("architecture_candidate_id") != candidate_id:
        raise SystemExit(f"REVIEW_MANIFEST_ID_MISMATCH: manifest is "
                         f"{cmanifest.get('architecture_candidate_id')} not {candidate_id}")

    index = acir.load_index(root, design)

    files: "list[dict]" = []
    for entry in cmanifest.get("files", []):
        rel = entry["path"]                      # e.g. contract/modules/M01.json
        abs_path = cdir / rel
        if _sha_file(abs_path) != entry["sha256"]:
            raise SystemExit(f"REVIEW_MANIFEST_TAMPERED_CANDIDATE: {rel} sha drift vs sealed manifest")
        text = abs_path.read_text(errors="replace")
        ftype, classification, authority = _classify(rel, True)
        source_rel = entry.get("source_path", rel).split("/architecture/")[-1]
        files.append({
            "path": rel,
            "sha256": entry["sha256"],
            "type": ftype,
            "authority_status": authority,
            "required": True,
            "classification": classification,
            "line_count": len(text.splitlines()),
            "section_index": _section_index(text),
            "object_ids": _file_object_ids(index, source_rel),
        })
    files.sort(key=lambda f: f["path"])

    manifest_id = _sha_bytes(
        json.dumps([candidate_id] + [[f["path"], f["sha256"]] for f in files],
                   sort_keys=True).encode())

    manifest = {
        "schema_version": "1.0",
        "artifact_type": "architecture_review_input_manifest",
        "design_name": design,
        "architecture_candidate_id": candidate_id,
        "acir_id": (index or {}).get("acir_id"),
        "generated_by": generated_by,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "manifest_id": manifest_id,
        "files": files,
        "expected_object_counts": _expected_counts(index),
        "scripts": [],
        "evidence": [],
        "frozen_rtl_boundary_refs": sorted(frozen_rtl_boundary_refs or []),
    }
    _validate(manifest, SCHEMA_NAME)
    out_path = _reports_dir(root, design) / "architecture_review_input_manifest.json"
    out_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


def coverage_check(root: "str | Path", design: str, *, candidate_id: str,
                   review_report: str) -> dict:
    """Verify a review report actually covered the manifest: full byte coverage on required files,
    the reviewer's declared object count reconciles with the manifest, and the candidate matches."""
    man_path = _reports_dir(root, design) / "architecture_review_input_manifest.json"
    if not man_path.is_file():
        raise SystemExit(f"REVIEW_COVERAGE_NO_MANIFEST: {man_path} (build it first)")
    manifest = json.loads(man_path.read_text())
    report = json.loads(Path(review_report).read_text())

    reasons: "list[str]" = []
    if report.get("architecture_candidate_id") != candidate_id:
        reasons.append(f"candidate mismatch: report={report.get('architecture_candidate_id')} "
                       f"want={candidate_id}")
    if manifest.get("architecture_candidate_id") != candidate_id:
        reasons.append("manifest candidate mismatch")
    cov = report.get("coverage_declaration", {})
    required_count = sum(1 for f in manifest.get("files", []) if f.get("required"))
    if not cov.get("byte_coverage_complete", False):
        reasons.append("byte_coverage_complete=false (required files not fully read, §10.2)")
    if not cov.get("reverse_discovery_performed", False):
        reasons.append("reverse_discovery_performed=false (denominator not swept, §3.1)")
    declared = cov.get("objects_read", 0)
    if declared < required_count:
        reasons.append(f"objects_read={declared} < required manifest files={required_count}")
    # an unread required object must be explicitly declared, not silent
    manifest_objs = {oid for f in manifest.get("files", []) for oid in f.get("object_ids", [])}
    declared_unread = {u["object_id"] for u in cov.get("unread_objects", [])}
    declared_reviewed = cov.get("objects_reviewed", 0)
    if manifest_objs and declared_reviewed + len(declared_unread) < len(manifest_objs):
        reasons.append(f"coverage gap: reviewed({declared_reviewed})+declared_unread"
                       f"({len(declared_unread)}) < manifest objects({len(manifest_objs)})")
    result = {
        "valid": not reasons,
        "candidate_id": candidate_id,
        "manifest_id": manifest.get("manifest_id"),
        "required_files": required_count,
        "manifest_object_count": len(manifest_objs),
        "reasons": reasons,
    }
    return result


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture review input manifest generator (§10.1).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--pretty", action="store_true")
    sub = ap.add_subparsers(dest="verb", required=True)

    b = sub.add_parser("build")
    b.add_argument("--candidate-id", required=True)
    b.add_argument("--generated-by", default="architecture_review_manifest.py")
    b.add_argument("--frozen-rtl-ref", action="append", default=[])

    c = sub.add_parser("coverage-check")
    c.add_argument("--candidate-id", required=True)
    c.add_argument("--review-report", required=True)

    args = ap.parse_args()
    indent = 2 if args.pretty else None

    if args.verb == "build":
        m = build(args.root, args.design, candidate_id=args.candidate_id,
                  generated_by=args.generated_by, frozen_rtl_boundary_refs=args.frozen_rtl_ref)
        print(json.dumps({"manifest_id": m["manifest_id"], "files": len(m["files"]),
                          "expected_object_counts": m["expected_object_counts"],
                          "acir_id": m["acir_id"]}, indent=indent, ensure_ascii=False))
        return 0

    if args.verb == "coverage-check":
        r = coverage_check(args.root, args.design, candidate_id=args.candidate_id,
                           review_report=args.review_report)
        print(json.dumps(r, indent=indent, ensure_ascii=False))
        return 0 if r["valid"] else 1

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
