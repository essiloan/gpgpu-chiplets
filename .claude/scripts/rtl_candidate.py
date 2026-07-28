#!/home/s8/Babel/.venv/bin/python
"""rtl_candidate.py — immutable RTL candidate identity + sealing.

The prior monolithic flow re-wrote RTL sources in place across iterations, so
lint_clean / static / review evidence could come from different source bytes than the
promoted set. This module gives every integrated RTL candidate an immutable,
content-addressed home so evaluators reference exactly what was sealed.

  rtl_candidate_id = RTL-C<nnnn>, a monotonic dir id.
  candidate_digest = deterministic sha256 over the sorted (relpath + sha256) integrated
                     source set + mas_set_id. Two runs that integrate byte-identical
                     sources against the same MAS set produce the same digest (duplicate
                     detection); any source or MAS change changes it.

seal() copies the integrated source set into
designs/<name>/rtl/candidates/<id>/src/**, writes manifest.json, and NEVER overwrites
canonical rtl/. verify-integrity() re-hashes each sealed file against the manifest and
refuses a mismatch (CANDIDATE_TAMPERED). Mirrors synth_candidate.py.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from datetime import datetime, timezone
from pathlib import Path


def _sha_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _sha_file(path: Path) -> str | None:
    if not path.is_file():
        return None
    return _sha_bytes(path.read_bytes())


def compute_candidate_digest(source_entries: list[tuple[str, str]], mas_set_id: str | None) -> str:
    """Deterministic digest over the sorted (relpath, sha256) source set + mas_set_id.
    source_entries: list of (relpath, sha256). Sorting makes it order-independent."""
    body = json.dumps({
        "sources": sorted([[rel, sha] for rel, sha in source_entries]),
        "mas_set_id": mas_set_id,
    }, sort_keys=True)
    return "d-" + _sha_bytes(body.encode())[:24]


def _candidates_base(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "rtl" / "candidates"


def _next_id(base: Path, prefix: str) -> str:
    existing = [p.name for p in base.glob(f"{prefix}-*") if p.is_dir()] if base.is_dir() else []
    nums = []
    for n in existing:
        try:
            nums.append(int(n.rsplit("-", 1)[1]))
        except ValueError:
            pass
    nxt = (max(nums) + 1) if nums else 1
    return f"{prefix}-{nxt:04d}"


def _resolve_source_set(sources: list[str], src_root: Path) -> list[tuple[str, Path, str]]:
    """Resolve each source file to (relpath, abspath, sha256). relpath is relative to
    src_root when the file is under it, else the file basename. Fail-closed on a missing
    source — a candidate never seals over a missing file."""
    resolved: list[tuple[str, Path, str]] = []
    for s in sources:
        p = Path(s)
        if not p.is_file():
            raise SystemExit(f"CANDIDATE_SOURCE_MISSING: {s}")
        try:
            rel = str(p.resolve().relative_to(src_root.resolve()))
        except ValueError:
            rel = p.name
        sha = _sha_file(p)
        if not sha:
            raise SystemExit(f"CANDIDATE_SOURCE_EMPTY: {s}")
        resolved.append((rel, p, sha))
    return resolved


def seal(root: str | Path, design: str, *, sources: list[str], mas_set_id: str | None,
         src_root: str | None = None, work_package_ids: list[str] | None = None,
         design_iteration: int | None = None) -> dict:
    """Seal an immutable candidate from the integrated source set. Copies each source into
    the candidate dir (never touches canonical rtl/), records per-file sha, and writes
    manifest.json. Returns the manifest."""
    base = _candidates_base(root, design)
    sroot = Path(src_root).resolve() if src_root else Path(root).resolve()
    resolved = _resolve_source_set(sources, sroot)
    source_entries = [(rel, sha) for rel, _p, sha in resolved]
    digest = compute_candidate_digest(source_entries, mas_set_id)

    cid = _next_id(base, "RTL-C")
    cdir = base / cid
    sdir = cdir / "src"
    sdir.mkdir(parents=True, exist_ok=True)

    files_manifest = []
    for rel, srcp, sha in resolved:
        dst = sdir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(srcp, dst)
        if _sha_file(dst) != sha:
            raise SystemExit(f"CANDIDATE_COPY_HASH_MISMATCH: {rel}")
        files_manifest.append({"path": str(Path("src") / rel), "sha256": sha,
                               "source_path": str(srcp)})

    manifest = {
        "rtl_candidate_id": cid,
        "design": design,
        "candidate_digest": digest,
        "mas_set_id": mas_set_id,
        "design_iteration": design_iteration,
        "work_package_ids": sorted(work_package_ids or []),
        "files": sorted(files_manifest, key=lambda x: x["path"]),
        "file_count": len(files_manifest),
        "immutable": True,
        "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


def show(root: str | Path, design: str, candidate_id: str) -> dict:
    mp = _candidates_base(root, design) / candidate_id / "manifest.json"
    if not mp.is_file():
        raise SystemExit(f"CANDIDATE_NOT_FOUND: {candidate_id}")
    return json.loads(mp.read_text())


def verify_integrity(root: str | Path, design: str, candidate_id: str) -> dict:
    """Re-hash each sealed file against the manifest + re-derive the candidate_digest.
    A file mismatch or digest mismatch = CANDIDATE_TAMPERED — refuse promotion / fan-in."""
    cdir = _candidates_base(root, design) / candidate_id
    mp = cdir / "manifest.json"
    if not mp.is_file():
        return {"rtl_candidate_id": candidate_id, "immutable": False, "reason": "CANDIDATE_NOT_FOUND"}
    man = json.loads(mp.read_text())
    mismatches = []
    source_entries = []
    for entry in man.get("files", []):
        fp = cdir / entry["path"]
        actual = _sha_file(fp)
        rel = str(Path(entry["path"]).relative_to("src")) if entry["path"].startswith("src/") else entry["path"]
        source_entries.append((rel, entry["sha256"]))
        if actual != entry["sha256"]:
            mismatches.append({"path": entry["path"], "recorded": entry["sha256"], "actual": actual})
    redigest = compute_candidate_digest(source_entries, man.get("mas_set_id"))
    digest_ok = (redigest == man.get("candidate_digest"))
    ok = (not mismatches) and digest_ok
    return {
        "rtl_candidate_id": candidate_id, "immutable": ok,
        "file_mismatches": mismatches,
        "recorded_digest": man.get("candidate_digest"), "recomputed_digest": redigest,
        "digest_match": digest_ok,
        "reason": None if ok else "CANDIDATE_TAMPERED",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL candidate identity + immutability.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("seal", help="seal an immutable candidate from an integrated source set")
    s.add_argument("--source", action="append", default=[], required=True,
                   help="path to an integrated source file (repeatable)")
    s.add_argument("--mas-set-id", default=None)
    s.add_argument("--src-root", default=None, help="root for computing relpaths (default --root)")
    s.add_argument("--work-package-id", action="append", default=[])
    s.add_argument("--design-iteration", type=int, default=None)

    sh = sub.add_parser("show", help="print a candidate manifest")
    sh.add_argument("--candidate-id", required=True)

    v = sub.add_parser("verify-integrity", help="re-hash + re-derive digest; non-zero on tamper")
    v.add_argument("--candidate-id", required=True)

    args = ap.parse_args()

    if args.cmd == "seal":
        man = seal(args.root, args.design, sources=args.source, mas_set_id=args.mas_set_id,
                   src_root=args.src_root, work_package_ids=args.work_package_id,
                   design_iteration=args.design_iteration)
        print(json.dumps(man, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "show":
        print(json.dumps(show(args.root, args.design, args.candidate_id), indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "verify-integrity":
        r = verify_integrity(args.root, args.design, args.candidate_id)
        print(json.dumps(r, indent=2, ensure_ascii=False))
        return 0 if r.get("immutable") else 1

    ap.error("specify seal|show|verify-integrity")


if __name__ == "__main__":
    raise SystemExit(main())
