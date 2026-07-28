#!/home/s8/Babel/.venv/bin/python
"""promote_pd_release.py — content-addressed release-candidate export + exact-byte promotion.

The release model is NOT "streamOut once and check the path exists" (plan §4.1/§4.12/§10.5).
It is:

    accepted physical checkpoint
      -> immutable, content-addressed candidate export (the GDS from bb-invoke-innovus
         release_candidate profile, registered under gdsii/candidates/<candidate_id>/)
      -> optional candidate-level PV (future Pegasus)
      -> promote the EXACT SAME bytes to gdsii/releases/<release_id>/ (rename/hardlink +
         sha256 verify; NEVER re-streamOut)

candidate_id = sha256(physical_checkpoint_sha + streamout_map_sha + merged_macro_gds_set_sha
                      + streamout_script_sha + actual_tool_version + output_gds_sha256)

If a candidate's bytes change after export/PV (tamper, re-streamOut, ECO), promotion is
REFUSED — the bytes no longer match the verified candidate. A new physical_revision +
new candidate is the only path forward.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path


def _sha(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def _set_sha(paths: list[Path]) -> str:
    """Stable hash of a SET of files: sorted list of (basename, sha256)."""
    items = sorted((p.name, _sha(p) or "missing") for p in paths)
    return hashlib.sha256(json.dumps(items).encode()).hexdigest()


def _gdsii(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "gdsii"


def export_candidate(root: str | Path, design: str, *, gds_path: str,
                     streamout_map: str, merged_macros: list[str] | None,
                     streamout_script: str, tool_version: str,
                     physical_checkpoint_sha: str) -> dict:
    """Register the produced GDS as a content-addressed candidate. The GDS itself is NOT
    re-streamOut'd here — it already exists from the release_candidate profile."""
    gds = Path(gds_path)
    gds_sha = _sha(gds)
    if not gds_sha:
        raise SystemExit(f"candidate GDS missing/empty: {gds}")
    map_sha = _sha(Path(streamout_map)) or "missing"
    macro_sha = _set_sha([Path(m) for m in (merged_macros or [])]) if merged_macros else "none"
    script_sha = _sha(Path(streamout_script)) or "missing"
    cid_input = (f"{physical_checkpoint_sha}|{map_sha}|{macro_sha}|{script_sha}|{tool_version}|{gds_sha}")
    candidate_id = "c-" + hashlib.sha256(cid_input.encode()).hexdigest()[:16]
    cand_dir = _gdsii(root, design) / "candidates" / candidate_id
    cand_dir.mkdir(parents=True, exist_ok=True)
    cand_gds = cand_dir / f"{design}.gds"
    # copy bytes (not move — the candidate is immutable; the source is the run-bundle GDS)
    cand_gds.write_bytes(gds.read_bytes())
    manifest = {
        "candidate_id": candidate_id, "design": design, "candidate_sha256": gds_sha,
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "physical_checkpoint_sha": physical_checkpoint_sha, "streamout_map_sha": map_sha,
        "merged_macro_gds_set_sha": macro_sha, "streamout_script_sha": script_sha,
        "actual_tool_version": tool_version, "gds_path": str(cand_gds),
        "source_gds_path": str(gds),
    }
    (cand_dir / "candidate.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def promote(root: str | Path, design: str, candidate_id: str, *, release_id: str | None = None) -> dict:
    """Promote a candidate to a release by copying its EXACT bytes and verifying the sha
    matches the recorded candidate_sha256. Refuses a tampered candidate."""
    cand_dir = _gdsii(root, design) / "candidates" / candidate_id
    cman_path = cand_dir / "candidate.json"
    if not cman_path.is_file():
        raise SystemExit(f"unknown candidate {candidate_id}")
    cman = json.loads(cman_path.read_text())
    cand_gds = cand_dir / f"{design}.gds"
    actual_sha = _sha(cand_gds)
    if actual_sha != cman["candidate_sha256"]:
        return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                "recorded": cman["candidate_sha256"], "actual": actual_sha,
                "detail": "candidate bytes changed after export/PV — refuse promotion"}
    rid = release_id or ("r-" + datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ"))
    rel_dir = _gdsii(root, design) / "releases" / rid
    rel_dir.mkdir(parents=True, exist_ok=True)
    rel_gds = rel_dir / f"{design}.gds"
    rel_gds.write_bytes(cand_gds.read_bytes())  # exact-byte copy
    rel_sha = _sha(rel_gds)
    if rel_sha != actual_sha:
        return {"promoted": False, "reason": "PROMOTION_COPY_HASH_MISMATCH",
                "candidate": actual_sha, "release": rel_sha}
    current = {"design": design, "release_id": rid, "candidate_id": candidate_id,
               "release_sha256": rel_sha, "candidate_sha256": actual_sha,
               "promoted_at": datetime.now(timezone.utc).isoformat(),
               "gds_path": str(rel_gds)}
    (_gdsii(root, design) / "current.json").write_text(json.dumps(current, indent=2))
    return {"promoted": True, "release_id": rid, "candidate_id": candidate_id,
            "release_sha256": rel_sha, "exact_byte_match": rel_sha == actual_sha,
            "gds_path": str(rel_gds)}


def main() -> int:
    ap = argparse.ArgumentParser(description="PD release candidate export + exact-byte promotion.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    e = sub.add_parser("export")
    e.add_argument("--gds-path", required=True)
    e.add_argument("--streamout-map", required=True)
    e.add_argument("--merged-macro", action="append", default=None)
    e.add_argument("--streamout-script", required=True)
    e.add_argument("--tool-version", required=True)
    e.add_argument("--physical-checkpoint-sha", required=True)
    p = sub.add_parser("promote")
    p.add_argument("--candidate-id", required=True)
    p.add_argument("--release-id", default=None)
    args = ap.parse_args()
    if args.cmd == "export":
        print(json.dumps(export_candidate(
            args.root, args.design, gds_path=args.gds_path, streamout_map=args.streamout_map,
            merged_macros=args.merged_macro, streamout_script=args.streamout_script,
            tool_version=args.tool_version, physical_checkpoint_sha=args.physical_checkpoint_sha), indent=2))
        return 0
    if args.cmd == "promote":
        r = promote(args.root, args.design, args.candidate_id, release_id=args.release_id)
        print(json.dumps(r, indent=2))
        return 0 if r["promoted"] else 1
    ap.error("specify export|promote")


if __name__ == "__main__":
    raise SystemExit(main())
