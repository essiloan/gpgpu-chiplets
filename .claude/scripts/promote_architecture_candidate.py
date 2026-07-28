#!/home/s8/Babel/.venv/bin/python
"""promote_architecture_candidate.py — exact-byte promotion of an accepted architecture release
candidate to the canonical compat paths (designs/<d>/{PRD.md, arch_spec/**, mas/**}).

The release model is NOT "the integrator wrote mas.json and the path exists" (mirrors
promote_rtl_candidate.py / promote_synth_candidate.py). It is: the fan-in-verified sealed
candidate (sealed by architecture_candidate.py under architecture/candidates/<ARCH-C>/, with a
manifest.json of per-file sha256 + a content-addressed candidate_digest) is copied EXACT
BYTE-FOR-BYTE to the canonical compat paths, and each sha256 is verified against the sealed
digest. A tampered candidate (bytes changed after sealing) is REFUSED — the only path forward
is a new design_iteration + new candidate.

This is the ONLY writer of PRD.md / arch_spec/ / mas/ (bba-arch-release EXACT_BYTE_PROMOTION).
Promotion additionally REFUSES unless validate_architecture_fanin.py reports valid=true over
the stage reports. On success it emits CANDIDATE_PROMOTED + HANDOFF_WRITTEN events (best-effort
shell to architecture_event_journal.py). The deterministic architecture_release_report.json is
written by assemble_architecture_release.py; this script promotes the bytes + records the event.

The canonical destination for each sealed file strips the candidate's `contract/` prefix and
re-roots under designs/<d>/ (contract/mas/mas.json → designs/<d>/mas/mas.json,
contract/PRD.md → designs/<d>/PRD.md, contract/arch_spec/x → designs/<d>/arch_spec/x). A sealed
file that maps to NO canonical compat path is left in the candidate (not promoted).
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
from validate_architecture_fanin import check_fanin, load_reports_strict  # type: ignore  # noqa: E402

_SCHEMA_DIR = Path(__file__).resolve().parents[1] / "schemas"


def _sha(path: Path) -> "str | None":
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
        raise SystemExit(f"PROMOTION_COPY_HASH_MISMATCH: {src}->{dst}: {src_sha} vs {dst_sha}")
    return dst_sha


def _canonical_rel(candidate_rel: str) -> "str | None":
    """Map a sealed manifest path (contract/<rel>) to its canonical compat rel under designs/<d>/.
    Returns None for a sealed file that has no canonical compat destination (left in-candidate)."""
    rel = candidate_rel
    if rel.startswith("contract/"):
        rel = rel[len("contract/"):]
    name = rel.split("/")[-1]
    if "/mas/" in ("/" + rel) or rel.startswith("mas/") or name == "mas.json":
        # everything under mas/ (or a bare mas.json) → mas/<tail>
        if rel.startswith("mas/"):
            return rel
        if "/mas/" in rel:
            return "mas/" + rel.split("/mas/")[-1]
        return "mas/mas.json"
    if rel == "PRD.md" or name == "PRD.md":
        return "PRD.md"
    if rel.startswith("arch_spec/"):
        return rel
    if "/arch_spec/" in rel:
        return "arch_spec/" + rel.split("/arch_spec/")[-1]
    return None


def _emit_event(root: Path, design: str, flow_id: str, event: str, **fields) -> None:
    """Best-effort append to the architecture event journal. Never blocks promotion on a journal
    hiccup — the journal is rebuildable and the release report is the durable proof."""
    journal = Path(__file__).resolve().parent / "architecture_event_journal.py"
    events_path = root / "designs" / design / "architecture" / "events.jsonl"
    if not journal.is_file():
        return
    cmd = [sys.executable, str(journal), "--events", str(events_path),
           "--flow-id", flow_id, "append", "--event", event]
    for k, v in fields.items():
        if v is not None:
            cmd += [f"--{k.replace('_', '-')}", str(v)]
    try:
        subprocess.run(cmd, capture_output=True, text=True, timeout=15)
    except Exception:  # noqa: BLE001
        pass


def promote(root: "str | Path", design: str, release_candidate_id: str, *,
            reports_dir: "str | None" = None, floor: str = "parsed-structural",
            flow_id: "str | None" = None, release_report: "str | None" = None) -> dict:
    """Promote a sealed architecture candidate to the canonical compat paths. Refuses if fan-in
    invalid, the report set is mixed/stale, the fan-in candidate != release candidate, the
    candidate manifest is missing, the candidate bytes were tampered, or (when a release report is
    given) the report/manifest candidate-id + contract-set digest disagree (Requirement 4)."""
    root = Path(root)
    cdir = root / "designs" / design / "architecture" / "candidates" / release_candidate_id
    cman_path = cdir / "manifest.json"
    if not cman_path.is_file():
        raise SystemExit(f"unknown release candidate {release_candidate_id} (no {cman_path})")
    cman = json.loads(cman_path.read_text())

    # Gate 1: fan-in must be valid over the stage reports — with STRICT discovery (HV-ARCH-REL-01):
    # reject duplicate-stage / mixed-candidate / stale-suffixed report sets before trusting fan-in.
    rdir = reports_dir or str(root / "designs" / design / "architecture" / "reports")
    strict = load_reports_strict(rdir)
    if strict["errors"]:
        return {"promoted": False, "reason": "REPORT_SET_REJECTED",
                "errors": strict["errors"],
                "detail": "duplicate-stage / mixed-candidate / stale report set — refuse promotion"}
    fanin = check_fanin(strict["reports"], floor=floor, reports_dir=rdir)
    if not fanin["valid"]:
        return {"promoted": False, "reason": "FANIN_INVALID",
                "fanin_reasons": fanin["reasons"],
                "detail": "validate_architecture_fanin failed — refuse promotion"}

    # Gate 1b (Requirement 3): the fan-in's candidate id MUST equal the release candidate being
    # promoted. Otherwise a stale report set (e.g. ARCH-C-0004) would promote a different sealed
    # candidate (ARCH-C-0007) on evidence that never evaluated it.
    fanin_cid = fanin.get("summary", {}).get("candidate_id")
    if fanin_cid != release_candidate_id:
        return {"promoted": False, "reason": "CANDIDATE_REPORT_MISMATCH",
                "release_candidate_id": release_candidate_id, "fanin_candidate_id": fanin_cid,
                "detail": "fanin.summary.candidate_id != release candidate — refuse promotion"}

    # Gate 1c (Requirement 4): when a release report is provided, IT must agree with the manifest
    # on candidate_id AND contract-set digest — release report, candidate manifest, and the
    # candidate-bound stage evidence must all name the same candidate + bytes.
    if release_report:
        rp = Path(release_report)
        if not rp.is_file():
            return {"promoted": False, "reason": "RELEASE_REPORT_MISSING", "path": str(rp)}
        try:
            rr = json.loads(rp.read_text())
        except (OSError, json.JSONDecodeError) as e:
            return {"promoted": False, "reason": "RELEASE_REPORT_UNREADABLE", "error": str(e)}
        rr_cid = rr.get("architecture_candidate_id")
        rr_digest = (rr.get("candidate_integrity") or {}).get("candidate_digest")
        man_digest = cman.get("candidate_digest")
        if rr_cid != release_candidate_id:
            return {"promoted": False, "reason": "RELEASE_REPORT_CANDIDATE_MISMATCH",
                    "release_report_candidate_id": rr_cid, "release_candidate_id": release_candidate_id}
        if rr_digest and man_digest and rr_digest != man_digest:
            return {"promoted": False, "reason": "CONTRACT_SET_DIGEST_MISMATCH",
                    "release_report_digest": rr_digest, "manifest_digest": man_digest,
                    "detail": "release report's candidate_integrity.candidate_digest != manifest digest"}

    # Gate 2: exact-byte candidate integrity + promote each sealed file that has a canonical dest.
    designs_root = root / "designs" / design
    promoted_outputs: list = []
    skipped: list = []
    for entry in cman.get("files", []):
        rel = entry["path"]                       # e.g. contract/mas/mas.json
        src = cdir / rel
        actual = _sha(src)
        if actual != entry.get("sha256"):
            return {"promoted": False, "reason": "CANDIDATE_TAMPERED",
                    "path": str(src), "recorded": entry.get("sha256"), "actual": actual,
                    "detail": "candidate bytes changed after sealing — refuse promotion"}
        canon_rel = _canonical_rel(rel)
        if not canon_rel:
            skipped.append(rel)
            continue
        dst = designs_root / canon_rel
        dst_sha = _exact_copy(src, dst)
        promoted_outputs.append({"path": f"designs/{design}/{canon_rel}", "sha256": dst_sha,
                                 "source": f"designs/{design}/architecture/candidates/{release_candidate_id}/{rel}"})

    if not promoted_outputs:
        return {"promoted": False, "reason": "NO_CANONICAL_OUTPUTS",
                "detail": f"candidate {release_candidate_id} has no files mapping to a compat path",
                "skipped": skipped}

    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    flow = flow_id or cman.get("flow_id") or f"ARCH-{design}"
    _emit_event(root, design, flow, "CANDIDATE_PROMOTED",
                stage="release", architecture_candidate_id=release_candidate_id,
                artifact=f"designs/{design}/mas/mas.json")

    return {"promoted": True, "architecture_candidate_id": release_candidate_id,
            "candidate_digest": cman.get("candidate_digest"),
            "promoted_outputs": sorted(promoted_outputs, key=lambda x: x["path"]),
            "skipped": skipped, "fanin_valid": True, "promoted_at": now}


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture release-candidate exact-byte canonical promotion.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--release-candidate-id", required=True)
    ap.add_argument("--reports-dir", default=None,
                    help="dir of architecture_<stage>_report*.json (default designs/<design>/architecture/reports)")
    ap.add_argument("--floor", default="parsed-structural")
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--release-report", default=None,
                    help="optional architecture_release_report.json to cross-check (Requirement 4): "
                         "its candidate_id + candidate_integrity.candidate_digest must match the manifest.")
    args = ap.parse_args()
    r = promote(args.root, args.design, args.release_candidate_id,
                reports_dir=args.reports_dir, floor=args.floor, flow_id=args.flow_id,
                release_report=args.release_report)
    print(json.dumps(r, indent=2, ensure_ascii=False))
    return 0 if r["promoted"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
