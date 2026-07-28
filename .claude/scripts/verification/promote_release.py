#!/home/s8/Babel/.venv/bin/python
"""promote_release.py — exact-byte promotion of an accepted verification release report + handoff.

bba-guru-verification refactor plan §12.5 (evidence index / stable accepted path) and §13.2
(project-side accepted view). Mirrors promote_synth_candidate.py: the release model is NOT
"assemble_release wrote a report and it exists" — it is that the ACCEPTED (promotion=accepted,
zero blockers) release report is copied EXACT BYTE-FOR-BYTE to the stable project path
downstream synthesis consumes, and the sha256 is re-verified to match. A report whose bytes
changed after acceptance, or whose promotion != accepted, is REFUSED.

Canonical outputs (stable external contract):
  designs/<design>/verif/reports/accepted/verif_release_report.json   ← the accepted report (exact bytes)
  designs/<design>/verif/reports/accepted/evidence_index.json         ← artifact-id → {path,digest,role}
  designs/<design>/verif/reports/accepted/verification_handoff.json   ← ready-for-synth contract
  designs/<design>/verif/reports/accepted/promotion_manifest.json     ← exact-byte proof

The verification_handoff conforms to verification_handoff.schema.json and binds the certified
verif_candidate_id + rtl_candidate_id to the release-report digest, profile, and blockers_zero.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from datetime import datetime, timezone
from pathlib import Path


def _sha_bytes(b: bytes) -> str:
    h = hashlib.sha256()
    h.update(b)
    return h.hexdigest()


def _sha(path: Path) -> str | None:
    if not path.is_file():
        return None
    return _sha_bytes(path.read_bytes())


def _exact_copy(src: Path, dst: Path) -> str:
    """Copy src→dst atomically (tempfile + os.replace) and verify the sha matches the source.
    Refuses a mismatched copy. The atomic replace guarantees a crash mid-promotion can never
    leave a partially-written 'accepted' file on disk (§18.1 exact-byte promotion)."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    src_sha = _sha(src)
    if not src_sha:
        raise SystemExit(f"promote: source missing/empty: {src}")
    payload = src.read_bytes()
    tmp = dst.with_name(f".{dst.name}.tmp.{os.getpid()}")
    try:
        tmp.write_bytes(payload)
        tmp_sha = _sha(tmp)
        assert tmp_sha is not None
        if tmp_sha != src_sha:
            raise SystemExit(f"PROMOTION_COPY_HASH_MISMATCH: {src}→{dst}: {src_sha} vs {tmp_sha}")
        os.replace(tmp, dst)
    finally:
        if tmp.exists():
            tmp.unlink()
    return src_sha


def promote(root: str | Path, design: str, release_report_path: str | Path,
            *, evidence_index: dict | None = None,
            approved_waiver_snapshot: list | None = None) -> dict:
    """Promote an accepted release report to the stable accepted/ path + write the handoff.
    Refuses a non-accepted report or one whose bytes changed after acceptance."""
    src = Path(release_report_path)
    if not src.is_file():
        raise SystemExit(f"release report not found: {src}")
    report = json.loads(src.read_text())

    # Re-verify the acceptance decision on the actual bytes we are about to promote.
    promotion = report.get("promotion") or report.get("metrics", {}).get("promotion")
    blockers = report.get("blockers", report.get("metrics", {}).get("blockers", []) or [])
    if promotion != "accepted":
        return {"promoted": False, "reason": "NOT_ACCEPTED",
                "detail": f"release promotion={promotion}; only 'accepted' promotes"}
    if blockers:
        return {"promoted": False, "reason": "BLOCKERS_PRESENT",
                "detail": f"{len(blockers)} blocker(s) present; refuse promotion", "blockers": blockers}

    cand = report.get("candidate", {}) or {}
    verif_cid = cand.get("verif_candidate_id") or report.get("metrics", {}).get("verif_candidate_id")
    rtl_cid = cand.get("rtl_candidate_id") or report.get("metrics", {}).get("rtl_candidate_id")
    profile_id = (report.get("provenance", {}) or {}).get("profile_id")
    if not verif_cid or not rtl_cid:
        return {"promoted": False, "reason": "CANDIDATE_INCOMPLETE",
                "detail": f"verif_candidate_id={verif_cid} rtl_candidate_id={rtl_cid}"}

    accepted_dir = Path(root) / "designs" / design / "verif" / "reports" / "accepted"
    accepted_dir.mkdir(parents=True, exist_ok=True)

    # exact-byte copy of the report + record its digest (the digest the handoff certifies)
    dst_report = accepted_dir / "verif_release_report.json"
    report_sha = _exact_copy(src, dst_report)

    # evidence index (§12.5): artifact-id → path/digest/role. Re-verify each digest on disk.
    ev_index = evidence_index or {}
    index_drift = []
    for aid, ent in ev_index.items():
        p = Path(ent.get("path", ""))
        recorded = ent.get("digest")
        actual = _sha(p) if p.is_file() else None
        if recorded and actual and recorded != actual:
            index_drift.append({"artifact_id": aid, "path": str(p),
                                "recorded": recorded, "actual": actual})
    if index_drift:
        return {"promoted": False, "reason": "EVIDENCE_INDEX_DRIFT",
                "detail": "evidence index digest(s) do not match on-disk bytes", "drift": index_drift}
    (accepted_dir / "evidence_index.json").write_text(
        json.dumps({"schema_version": "1.0", "artifacts": ev_index}, indent=2))

    # verification_handoff (verification_handoff.schema.json)
    handoff = {
        "schema_version": "1.0",
        "verif_candidate_id": verif_cid,
        "rtl_candidate_id": rtl_cid,
        "release_report_digest": report_sha,
        "profile_id": profile_id or "unknown",
        "blockers_zero": True,
        "approved_waiver_snapshot": approved_waiver_snapshot or [],
    }
    dst_handoff = accepted_dir / "verification_handoff.json"
    dst_handoff.write_text(json.dumps(handoff, indent=2))

    prom = {
        "design": design,
        "verif_candidate_id": verif_cid,
        "rtl_candidate_id": rtl_cid,
        "source_report": str(src),
        "promoted_report": str(dst_report),
        "release_report_digest": report_sha,
        "exact_byte_match": _sha(dst_report) == report_sha,
        "handoff": str(dst_handoff),
        "evidence_index": str(accepted_dir / "evidence_index.json"),
        "promoted_at": datetime.now(timezone.utc).isoformat(),
    }
    (accepted_dir / "promotion_manifest.json").write_text(json.dumps(prom, indent=2))
    return {"promoted": True, **prom}


def main() -> int:
    ap = argparse.ArgumentParser(description="Verification release exact-byte promotion + handoff writer.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--release-report", required=True)
    ap.add_argument("--evidence-index-json", default=None, help="artifact-id → {path,digest,role} map")
    ap.add_argument("--waiver-snapshot-json", default=None, help="approved waiver snapshot list")
    args = ap.parse_args()
    ev = json.loads(Path(args.evidence_index_json).read_text()) if args.evidence_index_json else None
    wv = json.loads(Path(args.waiver_snapshot_json).read_text()) if args.waiver_snapshot_json else None
    r = promote(args.root, args.design, args.release_report,
                evidence_index=ev, approved_waiver_snapshot=wv)
    print(json.dumps(r, indent=2))
    return 0 if r["promoted"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
