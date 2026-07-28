#!/home/s8/Babel/.venv/bin/python
"""promote_synth_candidate.py — exact-byte canonical promotion of an accepted release candidate.

The release model is NOT "Genus wrote netlist.v and the path exists" (refactor plan §4.1/§4.12).
It is: the accepted, fan-in-verified release candidate (already sealed by synth_candidate.py
under synthesis/candidates/release/<RC>/) is copied EXACT BYTE-FOR-BYTE to the stable
external paths PD consumes, and the sha256 is verified to match the sealed
candidate_netlist_sha256. A tampered candidate (bytes changed after sealing) is REFUSED —
the only path forward is a new design_iteration + new candidate.

Canonical outputs (refactor plan §7.3/§10.1 — external contract, stable paths):
  designs/<name>/synth/netlist.v        ← RC netlist (exact bytes)
  designs/<name>/synth/<top>.sdf        ← RC SDF
  designs/<name>/constraints/<name>.sdc ← accepted constraint SDC
plus the promotion_manifest.json recording the exact-byte proof.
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


def _exact_copy(src: Path, dst: Path) -> str:
    """Copy src→dst and verify the sha matches the source. Refuses a mismatched copy."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    src_sha = _sha(src)
    if not src_sha:
        raise SystemExit(f"promote: source missing/empty: {src}")
    dst.write_bytes(src.read_bytes())
    dst_sha = _sha(dst)
    assert dst_sha is not None  # just wrote dst
    if dst_sha != src_sha:
        raise SystemExit(f"PROMOTION_COPY_HASH_MISMATCH: {src}→{dst}: {src_sha} vs {dst_sha}")
    return dst_sha


def promote(root: str | Path, design: str, release_candidate_id: str, *,
            sdc_path: str | None = None, sdf_path: str | None = None,
            top_module: str | None = None) -> dict:
    """Promote a sealed release candidate to the canonical synth/ paths. Refuses a tampered
    candidate (sealed sha != actual)."""
    rdir = Path(root) / "designs" / design / "synthesis" / "candidates" / "release" / release_candidate_id
    rman_path = rdir / "release_candidate_manifest.json"
    if not rman_path.is_file():
        raise SystemExit(f"unknown release candidate {release_candidate_id}")
    rman = json.loads(rman_path.read_text())
    rc_net = Path(rman["netlist_path"])
    sealed_sha = rman["candidate_netlist_sha256"]
    actual = _sha(rc_net)
    if actual != sealed_sha:
        return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                "recorded": sealed_sha, "actual": actual,
                "detail": "release candidate bytes changed after sealing — refuse promotion"}

    synth_dir = Path(root) / "designs" / design / "synth"
    synth_dir.mkdir(parents=True, exist_ok=True)
    canonical_netlist = synth_dir / "netlist.v"
    net_sha = _exact_copy(rc_net, canonical_netlist)

    promoted_outputs = [{"path": str(canonical_netlist), "sha256": net_sha}]
    sdf_dst = None
    if sdf_path:
        sdf_dst = synth_dir / f"{top_module or design}.sdf"
        promoted_outputs.append({"path": str(sdf_dst), "sha256": _exact_copy(Path(sdf_path), sdf_dst)})
    sdc_dst = None
    if sdc_path:
        sdc_dst = Path(root) / "designs" / design / "constraints" / f"{design}.sdc"
        promoted_outputs.append({"path": str(sdc_dst), "sha256": _exact_copy(Path(sdc_path), sdc_dst)})

    prom = {
        "design": design, "release_candidate_id": release_candidate_id,
        "parent_logic_candidate_id": rman.get("parent_logic_candidate_id"),
        "netlist_transform": rman.get("netlist_transform"),
        "candidate_sha256": sealed_sha, "promoted_netlist_sha256": net_sha,
        "exact_byte_match": net_sha == sealed_sha,
        "canonical_outputs": promoted_outputs,
        "promoted_at": datetime.now(timezone.utc).isoformat(),
    }
    (synth_dir / "promotion_manifest.json").write_text(json.dumps(prom, indent=2))
    return {"promoted": True, **prom}


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis release-candidate exact-byte canonical promotion.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--release-candidate-id", required=True)
    ap.add_argument("--sdc-path", default=None)
    ap.add_argument("--sdf-path", default=None)
    ap.add_argument("--top-module", default=None)
    args = ap.parse_args()
    r = promote(args.root, args.design, args.release_candidate_id,
                sdc_path=args.sdc_path, sdf_path=args.sdf_path, top_module=args.top_module)
    print(json.dumps(r, indent=2))
    return 0 if r["promoted"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
