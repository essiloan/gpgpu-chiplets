#!/home/s8/Babel/.venv/bin/python
"""architecture_candidate.py — immutable architecture candidate identity + sealing.

The prior monolithic architect flow re-wrote spec artifacts in place across iterations, so
spec-review / static evidence could come from different bytes than the promoted set. This
module gives every integrated architecture contract an immutable, content-addressed home so
evaluators reference exactly what was sealed.

  architecture_candidate_id = ARCH-C<nnnn>, a monotonic dir id.
  candidate_digest = deterministic sha256 over the sorted (relpath + sha256) canonical
                     contract set + authority_set_id. Two runs that integrate byte-identical
                     contracts against the same authority set produce the same digest
                     (duplicate detection); any contract or authority change changes it.

The sealed set is the CANONICAL contract set (authority_registry, requirement set, module
contracts, connection graph, ACIR, arch_spec authorities) — NOT the derived markdown/RDL
renders (those are regenerated from the candidate). seal() copies the contract set into
designs/<name>/architecture/candidates/<id>/contract/**, writes manifest.json, and NEVER
overwrites the compat paths (PRD.md/arch_spec/mas — only release promotion touches those).
verify-integrity() re-hashes each sealed file against the manifest and refuses a mismatch
(CANDIDATE_TAMPERED). Mirrors rtl_candidate.py.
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


def _sha_file(path: Path) -> "str | None":
    if not path.is_file():
        return None
    return _sha_bytes(path.read_bytes())


def compute_candidate_digest(contract_entries: "list[tuple[str, str]]",
                             authority_set_id: "str | None") -> str:
    """Deterministic digest over the sorted (relpath, sha256) contract set + authority_set_id.
    contract_entries: list of (relpath, sha256). Sorting makes it order-independent."""
    body = json.dumps({
        "contracts": sorted([[rel, sha] for rel, sha in contract_entries]),
        "authority_set_id": authority_set_id,
    }, sort_keys=True)
    return "d-" + _sha_bytes(body.encode())[:24]


def _candidates_base(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "candidates"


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


def _resolve_contract_set(contracts: "list[str]", src_root: Path) -> "list[tuple[str, Path, str]]":
    """Resolve each contract file to (relpath, abspath, sha256). relpath is relative to
    src_root when the file is under it, else the file basename. Fail-closed on a missing
    contract — a candidate never seals over a missing file."""
    resolved = []
    for s in contracts:
        p = Path(s)
        if not p.is_file():
            raise SystemExit(f"CANDIDATE_CONTRACT_MISSING: {s}")
        try:
            rel = str(p.resolve().relative_to(src_root.resolve()))
        except ValueError:
            rel = p.name
        sha = _sha_file(p)
        if not sha:
            raise SystemExit(f"CANDIDATE_CONTRACT_EMPTY: {s}")
        resolved.append((rel, p, sha))
    return resolved


def seal(root: "str | Path", design: str, *, contracts: "list[str]",
         authority_set_id: "str | None", src_root: "str | None" = None,
         work_package_ids: "list[str] | None" = None,
         design_iteration: "int | None" = None,
         candidate_id: "str | None" = None) -> dict:
    """Seal an immutable candidate from the canonical contract set. Copies each contract into
    the candidate dir (never touches the compat paths), records per-file sha, and writes
    manifest.json. Returns the manifest.

    candidate_id: explicit ARCH-Cxxxx override. Needed when the directory-scan _next_id would
    collide with a LOGICALLY-occupied id that never got a sealed dir (e.g. a coverage-successor
    candidate accepted in flow-state without candidates/<id>/). Fail-closed: the explicit id must
    match ARCH-C<4digits>, must NOT already have a sealed dir, and must be strictly greater than
    every existing sealed candidate number (never re-seal or go backwards)."""
    base = _candidates_base(root, design)
    sroot = Path(src_root).resolve() if src_root else Path(root).resolve()
    resolved = _resolve_contract_set(contracts, sroot)
    contract_entries = [(rel, sha) for rel, _p, sha in resolved]
    digest = compute_candidate_digest(contract_entries, authority_set_id)

    if candidate_id is not None:
        import re as _re
        if not _re.fullmatch(r"ARCH-C-[0-9]{4}", candidate_id):
            raise SystemExit(f"CANDIDATE_ID_MALFORMED: {candidate_id}")
        if (base / candidate_id).is_dir():
            raise SystemExit(f"CANDIDATE_ID_COLLISION: {candidate_id} already sealed")
        want = int(candidate_id.rsplit("-", 1)[1])
        existing_nums = [int(p.name.rsplit("-", 1)[1]) for p in base.glob("ARCH-C-*")
                         if p.is_dir() and p.name.rsplit("-", 1)[1].isdigit()]
        if existing_nums and want <= max(existing_nums):
            raise SystemExit(f"CANDIDATE_ID_NOT_MONOTONIC: {candidate_id} <= existing max "
                             f"ARCH-C-{max(existing_nums):04d}")
        cid = candidate_id
    else:
        cid = _next_id(base, "ARCH-C")
    cdir = base / cid
    sdir = cdir / "contract"
    sdir.mkdir(parents=True, exist_ok=True)

    files_manifest = []
    for rel, srcp, sha in resolved:
        dst = sdir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(srcp, dst)
        if _sha_file(dst) != sha:
            raise SystemExit(f"CANDIDATE_COPY_HASH_MISMATCH: {rel}")
        files_manifest.append({"path": str(Path("contract") / rel), "sha256": sha,
                               "source_path": str(srcp)})

    manifest = {
        "architecture_candidate_id": cid,
        "design": design,
        "candidate_digest": digest,
        "authority_set_id": authority_set_id,
        "design_iteration": design_iteration,
        "work_package_ids": sorted(work_package_ids or []),
        "files": sorted(files_manifest, key=lambda x: x["path"]),
        "file_count": len(files_manifest),
        "immutable": True,
        "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


def show(root: "str | Path", design: str, candidate_id: str) -> dict:
    mp = _candidates_base(root, design) / candidate_id / "manifest.json"
    if not mp.is_file():
        raise SystemExit(f"CANDIDATE_NOT_FOUND: {candidate_id}")
    return json.loads(mp.read_text())


def verify_integrity(root: "str | Path", design: str, candidate_id: str) -> dict:
    """Re-hash each sealed file against the manifest + re-derive the candidate_digest. A
    file mismatch or digest mismatch = CANDIDATE_TAMPERED — refuse promotion / fan-in."""
    cdir = _candidates_base(root, design) / candidate_id
    mp = cdir / "manifest.json"
    if not mp.is_file():
        return {"architecture_candidate_id": candidate_id, "immutable": False,
                "reason": "CANDIDATE_NOT_FOUND"}
    man = json.loads(mp.read_text())
    mismatches = []
    contract_entries = []
    for entry in man.get("files", []):
        fp = cdir / entry["path"]
        actual = _sha_file(fp)
        rel = str(Path(entry["path"]).relative_to("contract")) \
            if entry["path"].startswith("contract/") else entry["path"]
        contract_entries.append((rel, entry["sha256"]))
        if actual != entry["sha256"]:
            mismatches.append({"path": entry["path"], "recorded": entry["sha256"], "actual": actual})
    redigest = compute_candidate_digest(contract_entries, man.get("authority_set_id"))
    digest_ok = (redigest == man.get("candidate_digest"))
    ok = (not mismatches) and digest_ok
    return {
        "architecture_candidate_id": candidate_id, "immutable": ok,
        "file_mismatches": mismatches,
        "recorded_digest": man.get("candidate_digest"), "recomputed_digest": redigest,
        "digest_match": digest_ok,
        "reason": None if ok else "CANDIDATE_TAMPERED",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture candidate identity + immutability.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("seal", help="seal an immutable candidate from a canonical contract set")
    s.add_argument("--contract", action="append", default=[], required=True,
                   help="path to a canonical contract file (repeatable)")
    s.add_argument("--authority-set-id", default=None)
    s.add_argument("--src-root", default=None, help="root for computing relpaths (default --root)")
    s.add_argument("--work-package-id", action="append", default=[])
    s.add_argument("--design-iteration", type=int, default=None)
    s.add_argument("--candidate-id", default=None,
                   help="explicit ARCH-Cxxxx override (fail-closed: must be monotonic + no dir "
                        "collision). For successor rounds where directory-scan next-id would "
                        "collide with a logically-occupied id.")

    sh = sub.add_parser("show", help="print a candidate manifest")
    sh.add_argument("--candidate-id", required=True)

    v = sub.add_parser("verify-integrity", help="re-hash + re-derive digest; non-zero on tamper")
    v.add_argument("--candidate-id", required=True)

    args = ap.parse_args()

    if args.cmd == "seal":
        man = seal(args.root, args.design, contracts=args.contract,
                   authority_set_id=args.authority_set_id, src_root=args.src_root,
                   work_package_ids=args.work_package_id, design_iteration=args.design_iteration,
                   candidate_id=args.candidate_id)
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
