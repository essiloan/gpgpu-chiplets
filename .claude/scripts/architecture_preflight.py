#!/home/s8/Babel/.venv/bin/python
"""architecture_preflight.py — deterministic architecture-flow input freshness + readiness.

Frozen once per bba-architect flow at preflight. Resolves the design paths, checks the idea
input freshness (a stable idea_set_id sha256 over the sorted idea/*.md set), and records
which downstream compat/authority artifacts already exist (so a resume knows what stage to
re-enter). Fail-closed: a missing idea input → status=BLOCKED_INPUT with reasons, so the
coordinator never starts an architecture run against an absent idea.

This is the architecture analog of rtl_preflight.py — but where RTL verifies a MAS handoff,
here the idea is the sole hard input and everything downstream (PRD, arch_spec authorities,
MAS) is produced by this stage. Probe order is deterministic and never raises on a benign
miss: each input records present/absent + a reason.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas").is_dir():
            return anc
    return Path.cwd()


def _sha_file(path: Path) -> "str | None":
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _design_root(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design


def resolve_paths(root: "str | Path", design: str) -> dict:
    d = _design_root(root, design)
    return {
        "design_root": d,
        "idea_dir": d / "idea",
        "prd_md": d / "PRD.md",
        "arch_spec_dir": d / "arch_spec",
        "mas_json": d / "mas" / "mas.json",
        "architecture_dir": d / "architecture",
        "authority_registry": d / "architecture" / "authority_registry.json",
        "state": d / "architecture" / "architecture_flow_state.json",
        "events": d / "architecture" / "events.jsonl",
    }


def _idea_files(idea_dir: Path) -> "list[Path]":
    if not idea_dir.is_dir():
        return []
    return sorted(p for p in idea_dir.rglob("*.md") if p.is_file())


def compute_idea_set_id(idea_dir: Path) -> "str | None":
    """Stable content-addressed id over the sorted idea/*.md set. sha256 over the sorted
    (relpath, filesha) pairs, prefixed. None when no idea file is present."""
    files = _idea_files(idea_dir)
    if not files:
        return None
    body = json.dumps(sorted(
        [str(p.relative_to(idea_dir)), _sha_file(p)] for p in files
    ), sort_keys=True)
    return "idea-" + hashlib.sha256(body.encode()).hexdigest()[:24]


def check_idea_freshness(idea_dir: Path, expected_idea_set_id: "str | None") -> dict:
    """Confirm at least one idea file exists + (optionally) matches an expected id. A
    mismatch means the run was frozen against a different idea set than the current one."""
    files = _idea_files(idea_dir)
    if not files:
        return {"present": False, "idea_set_id": None, "fresh": False, "file_count": 0,
                "reason": "IDEA_MISSING"}
    actual = compute_idea_set_id(idea_dir)
    if expected_idea_set_id and actual != expected_idea_set_id:
        return {"present": True, "idea_set_id": actual, "fresh": False,
                "file_count": len(files), "reason": "IDEA_SET_ID_STALE",
                "expected_idea_set_id": expected_idea_set_id}
    return {"present": True, "idea_set_id": actual, "fresh": True,
            "file_count": len(files), "reason": None}


def _artifact_probe(path: Path) -> dict:
    return {"present": path.exists(), "sha256": _sha_file(path) if path.is_file() else None}


def run(root: "str | Path", design: str, *, expected_idea_set_id: "str | None" = None,
        out: "str | Path | None" = None) -> dict:
    """Run the preflight. Fail-closed aggregate: BLOCKED_INPUT if the idea input is
    missing/stale, else READY. Downstream artifact presence is recorded (not required) so a
    resume knows the furthest completed stage."""
    paths = resolve_paths(root, design)
    idea = check_idea_freshness(paths["idea_dir"], expected_idea_set_id)

    blockers = []
    if not idea["fresh"]:
        blockers.append(idea["reason"] or "IDEA_NOT_FRESH")

    downstream = {
        "prd_md": _artifact_probe(paths["prd_md"]),
        "arch_spec_dir": {"present": paths["arch_spec_dir"].is_dir()},
        "mas_json": _artifact_probe(paths["mas_json"]),
        "authority_registry": _artifact_probe(paths["authority_registry"]),
        "state": _artifact_probe(paths["state"]),
    }

    status = "READY" if not blockers else "BLOCKED_INPUT"
    body = {"idea": idea, "downstream": downstream}
    preflight_id = "pf-" + hashlib.sha256(
        json.dumps(body, sort_keys=True, default=str).encode()).hexdigest()[:16]

    manifest = {
        "preflight_id": preflight_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "design": design,
        "root": str(Path(root).resolve()),
        "status": status,
        "blockers": blockers,
        "idea_set_id": idea["idea_set_id"],
        "resolved_paths": {k: str(v) for k, v in paths.items()},
        "inputs": body,
    }

    outp = Path(out) if out else paths["architecture_dir"] / "architecture_preflight.json"
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    manifest["_written_to"] = str(outp)
    return manifest


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Architecture flow preflight: idea freshness + downstream readiness.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="run the preflight and write architecture_preflight.json")
    r.add_argument("--expected-idea-set-id", default=None,
                   help="if set, the idea is stale unless its computed id matches this")
    r.add_argument("--out", default=None)
    args = ap.parse_args()

    if args.cmd == "run":
        m = run(args.root, args.design, expected_idea_set_id=args.expected_idea_set_id,
                out=args.out)
        print(json.dumps(m, indent=2, ensure_ascii=False))
        return 0 if m["status"] == "READY" else 1

    ap.error("specify run")


if __name__ == "__main__":
    raise SystemExit(main())
