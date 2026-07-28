#!/home/s8/Babel/.venv/bin/python
"""promote_rtl_candidate.py — exact-byte promotion of an accepted RTL release candidate.

The release model is NOT "the implementer wrote GPU.sv and the path exists" (mirrors
promote_synth_candidate.py / promote_pd_release.py). It is: the fan-in-verified sealed
candidate (file_list.f + per-unit .sv, sealed by rtl_candidate.py under
rtl/candidates/<RC>/) is copied EXACT BYTE-FOR-BYTE to the canonical ready-for-verification
paths, and each sha256 is verified against the sealed digest. A tampered candidate (bytes
changed after sealing) is REFUSED — the only path forward is a new design_iteration + new
candidate. Promotion additionally REFUSES unless:
  - validate_rtl_fanin.py reports valid=true over the stage reports, AND
  - the frozen-source integrity holds (read-only-exact-digest partitions unchanged).

On success it writes the rtl_release_report.json (rtl_release_report.schema.json) and emits
CANDIDATE_PROMOTED + HANDOFF_WRITTEN events (best-effort shell to rtl_event_journal.py).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_rtl_fanin import check_fanin, _load_reports  # type: ignore

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"


def _sha(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def _exact_copy(src: Path, dst: Path) -> str:
    """Copy src→dst and verify the dst sha matches the source. Refuses a mismatched copy."""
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


def _emit_event(root: Path, design: str, flow_id: str, event: str, **fields) -> None:
    """Best-effort append to the RTL event journal. Never blocks promotion on a journal
    hiccup — the journal is rebuildable and the release report is the durable proof."""
    journal = Path(__file__).resolve().parent / "rtl_event_journal.py"
    events_path = root / "designs" / design / "rtl" / "events.jsonl"
    if not journal.is_file():
        return
    cmd = [sys.executable, str(journal), "--events", str(events_path),
           "--flow-id", flow_id, "--event", event]
    for k, v in fields.items():
        if v is not None:
            cmd += [f"--{k.replace('_', '-')}", str(v)]
    try:
        subprocess.run(cmd, capture_output=True, text=True, timeout=15)
    except Exception:  # noqa: BLE001
        pass


def _record_release_state(root: Path, design: str, rtl_candidate_id: str) -> None:
    """Best-effort: pin accepted_rtl_candidate_id + status=RELEASED into rtl_flow_state.json
    via rtl_state.record_release (schema-validated save). CANDIDATE_PROMOTED/HANDOFF_WRITTEN
    are already emitted by the caller, so this does NOT emit another event. Never blocks
    promotion — the release report is the durable proof."""
    state_mod = Path(__file__).resolve().parent / "rtl_state.py"
    if not state_mod.is_file():
        return
    try:
        import importlib
        rtl_state = importlib.import_module("rtl_state")
        sp = rtl_state.state_path_for(root, design)
        state = rtl_state.load(sp)
        if state is None:
            return
        rtl_state.record_release(state, rtl_candidate_id)
        rtl_state.save(sp, state)
    except Exception:  # noqa: BLE001
        pass


def promote(root: str | Path, design: str, release_candidate_id: str, *,
            reports_dir: str | None = None, profile: dict | None = None,
            flow_id: str | None = None,
            frozen_expected_digest: str | None = None,
            frozen_actual_digest: str | None = None) -> dict:
    """Promote a sealed RTL release candidate to the canonical ready-for-verification
    paths. Refuses if fan-in invalid, frozen integrity broken, or candidate tampered."""
    root = Path(root)
    rdir = root / "designs" / design / "rtl" / "candidates" / release_candidate_id
    # rtl_candidate.py seal writes manifest.json (not candidate_manifest.json); accept both
    # for backward compatibility, preferring the canonical manifest.json the sealer produces.
    cman_path = rdir / "manifest.json"
    if not cman_path.is_file():
        legacy = rdir / "candidate_manifest.json"
        if legacy.is_file():
            cman_path = legacy
    if not cman_path.is_file():
        raise SystemExit(f"unknown release candidate {release_candidate_id} (no {cman_path})")
    cman = json.loads(cman_path.read_text())

    # Gate 1: fan-in must be valid over the stage reports.
    rdir_reports = reports_dir or str(root / "designs" / design / "rtl" / "reports")
    fanin = check_fanin(_load_reports(rdir_reports), profile)
    if not fanin["valid"]:
        return {"promoted": False, "reason": "FANIN_INVALID",
                "fanin_reasons": fanin["reasons"], "detail": "validate_rtl_fanin failed — refuse promotion"}

    # Gate 2: frozen-source integrity. Prefer explicit CLI digests, else the manifest's.
    fi_expected = frozen_expected_digest if frozen_expected_digest is not None else cman.get("frozen_expected_digest")
    fi_actual = frozen_actual_digest if frozen_actual_digest is not None else cman.get("frozen_actual_digest")
    frozen_match = (fi_expected is not None and fi_expected == fi_actual)
    if fi_expected is not None and not frozen_match:
        return {"promoted": False, "reason": "FROZEN_INTEGRITY_BROKEN",
                "expected": fi_expected, "actual": fi_actual,
                "detail": "read-only-exact-digest partition changed — hard release block"}

    # Gate 3: exact-byte candidate integrity + promote each sealed output.
    sealed_outputs = cman.get("outputs", [])  # [{path, sha256, canonical?}]
    canonical_root = root / "designs" / design / "rtl"
    promoted_outputs: list[dict] = []
    if sealed_outputs:
        for o in sealed_outputs:
            src = Path(o["path"])
            if not src.is_absolute():
                src = rdir / src
            actual = _sha(src)
            if actual != o.get("sha256"):
                return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                        "path": str(src), "recorded": o.get("sha256"), "actual": actual,
                        "detail": "release candidate bytes changed after sealing — refuse promotion"}
            # Canonical destination: manifest may name it, else mirror the basename under rtl/.
            canon_rel = o.get("canonical") or src.name
            dst = canonical_root / canon_rel
            dst_sha = _exact_copy(src, dst)
            promoted_outputs.append({"path": str(dst), "sha256": dst_sha})
    else:
        # Fallback: rtl_candidate.py seal writes a `files[]` manifest (path=src/<repo-rel>,
        # sha256, source_path=canonical origin) rather than `outputs[]`. The RTL is authored
        # directly at the canonical paths, so the candidate `src/` is a verified snapshot of
        # them. Exact-byte promotion here = confirm the sealed snapshot AND the canonical tree
        # both still match the recorded sha (no redundant copy of the frozen tree onto itself).
        for f in cman.get("files", []):
            recorded = f.get("sha256")
            sealed = rdir / f["path"]
            sealed_sha = _sha(sealed)
            if sealed_sha != recorded:
                return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                        "path": str(sealed), "recorded": recorded, "actual": sealed_sha,
                        "detail": "sealed candidate snapshot changed after sealing — refuse promotion"}
            canon = Path(f.get("source_path") or "")
            if canon and canon.is_file():
                canon_sha = _sha(canon)
                if canon_sha != recorded:
                    return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                            "path": str(canon), "recorded": recorded, "actual": canon_sha,
                            "detail": "canonical bytes diverge from sealed candidate — refuse promotion"}
                promoted_outputs.append({"path": str(canon), "sha256": recorded})

    if not promoted_outputs:
        return {"promoted": False, "reason": "NO_SEALED_OUTPUTS",
                "detail": f"candidate {release_candidate_id} manifest has no outputs to promote"}

    now = datetime.now(timezone.utc).isoformat()
    flow = flow_id or cman.get("flow_id") or f"RTL-{design}"
    fanin_checks = fanin["checks"]

    release_report = {
        "schema_version": "1.0",
        "artifact_type": "rtl_release_report",
        "design_name": design,
        "flow_id": flow,
        "stage": "release",
        "worker": "bba-rtl-release",
        "status": "pass",
        "evidence_grade": fanin["summary"].get("evidence_grade", "superlint-structural"),
        "started_at": now,
        "ended_at": now,
        "rtl_candidate_id": release_candidate_id,
        "fanin_result": {"valid": fanin["valid"], "checks": fanin_checks, "reasons": fanin["reasons"]},
        "frozen_integrity": {
            "expected_digest": fi_expected,
            "actual_digest": fi_actual,
            "match": bool(frozen_match) if fi_expected is not None else True,
            "file_count": cman.get("frozen_file_count"),
        },
        "promoted_outputs": promoted_outputs,
        "outputs": promoted_outputs,
    }
    # Schema-validate the release report — fail-closed.
    import jsonschema
    jsonschema.Draft7Validator(
        json.loads((_SCHEMA_DIR / "rtl_release_report.schema.json").read_text())
    ).validate(release_report)

    rr_path = canonical_root / "rtl_release_report.json"
    rr_path.parent.mkdir(parents=True, exist_ok=True)
    rr_text = json.dumps(release_report, indent=2, ensure_ascii=False)
    rr_path.write_text(rr_text)
    rr_sha = hashlib.sha256(rr_text.encode()).hexdigest()

    _emit_event(root, design, flow, "CANDIDATE_PROMOTED",
                stage="release", rtl_candidate_id=release_candidate_id, artifact=str(rr_path))
    _emit_event(root, design, flow, "HANDOFF_WRITTEN",
                stage="release", rtl_candidate_id=release_candidate_id, artifact=str(rr_path))

    # Durably pin the accepted candidate into the flow-state snapshot (best-effort, mirrors
    # the journal). Without this the snapshot's accepted_rtl_candidate_id stays stale even
    # though the release report + journal are correct.
    _record_release_state(root, design, release_candidate_id)

    return {"promoted": True, "release_candidate_id": release_candidate_id,
            "release_report": str(rr_path), "release_report_sha256": rr_sha,
            "promoted_outputs": promoted_outputs, "frozen_match": frozen_match,
            "fanin_valid": True, "promoted_at": now}


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL release-candidate exact-byte canonical promotion.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--release-candidate-id", required=True)
    ap.add_argument("--reports-dir", default=None, help="dir of rtl_<stage>_report*.json (default designs/<design>/rtl/reports)")
    ap.add_argument("--profile-json", default=None)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--frozen-expected-digest", default=None)
    ap.add_argument("--frozen-actual-digest", default=None)
    args = ap.parse_args()
    profile = None
    if args.profile_json:
        try:
            profile = json.loads(Path(args.profile_json).read_text())
        except Exception:  # noqa: BLE001
            profile = None
    r = promote(args.root, args.design, args.release_candidate_id,
                reports_dir=args.reports_dir, profile=profile, flow_id=args.flow_id,
                frozen_expected_digest=args.frozen_expected_digest,
                frozen_actual_digest=args.frozen_actual_digest)
    print(json.dumps(r, indent=2))
    return 0 if r["promoted"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
