#!/home/s8/Babel/.venv/bin/python
"""pd_candidate.py — floorplan/physical/release candidate identity + lineage for PD.

Mirrors synth_candidate.py for the physical-design stage (refactor plan §4.1/§7.2/§10.5).
The OLD monolithic PD flow had no candidate lineage — a single Innovus run overwrote one
.enc, so timing/power/DRC/LEC/GDS could each correspond to a different physical state.
This module gives every PD candidate an immutable, identity-addressed home and splits the
lineage a single `route_revision` could not carry:

  floorplan candidate (PD-FCxxxx) — sealed when the floorplan+PDN checkpoint is accepted;
                                     the implementation worker restores it READ-ONLY.
  physical candidate  (PD-PCxxxx) — the immutable physical_revision: place/CTS/route/opt
                                     output (.enc + DEF + post-route netlist). Every closure
                                     worker consumes exactly this checkpoint.
  release candidate    (PD-Rxxxx) — content-addressed GDS derived from a physical candidate
                                     via exact-byte streamOut (managed by promote_pd_release).

Identity fields (§10.4/§10.5):
  candidate_build_id       — sha over the input vector (netlist + SDC + MAS floorplan/PDN
                             intent + PDK/tool version + Innovus strategy).
  checkpoint_sha256        — content hash of the .enc checkpoint (computed by the Innovus
                             runner over the saveDesign dir; recorded + checked at fan-in).
  parent_floorplan_candidate_id / parent_physical_candidate_id / physical_revision.

Lineage: PD-R → PD-PC → PD-FC → canonical netlist. The fan-in validator
(validate_pd_fanin) requires every read-only closure stage to reference the SAME
PD-PC checkpoint_sha, and the GDS candidate sha to equal the promoted release bytes.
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


def compute_build_id(*, netlist_path: str | None, sdc_path: str | None, mas_path: str | None,
                     top: str, pdk_tool_version: str | None, strategy_json: str | None,
                     floorplan_intent: str | None = None) -> str:
    """sha256 over the ordered input vector that changes the physical implementation
    (refactor plan §10.4). Evaluator feedback (timing/power/DRC change requests) is excluded
    — only when it produces a strategy/input diff does the build_id change."""
    body = json.dumps({
        "netlist_sha": _sha(Path(netlist_path)) if netlist_path else None,
        "sdc_sha": _sha(Path(sdc_path)) if sdc_path else None,
        "mas_sha": _sha(Path(mas_path)) if mas_path else None,
        "top": top,
        "pdk_tool_version": pdk_tool_version,
        "floorplan_intent": floorplan_intent,
        "strategy": strategy_json,
    }, sort_keys=True)
    return "b-" + hashlib.sha256(body.encode()).hexdigest()[:16]


def _next_id(d: Path, prefix: str) -> str:
    existing = [p.name for p in d.glob(f"{prefix}-*") if p.is_dir()]
    nums = []
    for n in existing:
        try:
            nums.append(int(n.rsplit("-", 1)[1]))
        except ValueError:
            pass
    nxt = (max(nums) + 1) if nums else 1
    return f"{prefix}-{nxt:04d}"


def seal_floorplan(root: str | Path, design: str, *, build_id: str, checkpoint_path: str,
                   checkpoint_sha256: str, floorplan_strategy: dict | None = None) -> dict:
    """Seal a floorplan candidate (PD-FC). The .enc checkpoint stays where Innovus wrote it;
    this records its immutable identity so the implementation worker restores exactly it
    and any floorplan change produces a new PD-FC + invalidates downstream."""
    if not checkpoint_sha256:
        raise SystemExit("seal-floorplan requires --checkpoint-sha256 (hash of the .enc saveDesign dir)")
    base = Path(root) / "designs" / design / "pd" / "candidates" / "floorplan"
    base.mkdir(parents=True, exist_ok=True)
    cid = _next_id(base, "PD-FC")
    cdir = base / cid
    cdir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "candidate_id": cid, "kind": "floorplan", "design": design,
        "candidate_build_id": build_id, "checkpoint_path": checkpoint_path,
        "checkpoint_sha256": checkpoint_sha256, "floorplan_strategy": floorplan_strategy or {},
        "immutable": True, "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "floorplan_candidate_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def seal_physical(root: str | Path, design: str, *, parent_floorplan_candidate_id: str,
                  build_id: str, physical_revision: int, checkpoint_path: str,
                  checkpoint_sha256: str, postroute_netlist_sha256: str | None = None,
                  implementation_strategy: dict | None = None) -> dict:
    """Seal a physical candidate (PD-PC) — the immutable physical_revision. Every read-only
    closure worker (extraction/timing/power/physverify/LEC) consumes exactly this checkpoint."""
    if not checkpoint_sha256:
        raise SystemExit("seal-physical requires --checkpoint-sha256")
    fdir = Path(root) / "designs" / design / "pd" / "candidates" / "floorplan" / parent_floorplan_candidate_id
    if not (fdir / "floorplan_candidate_manifest.json").is_file():
        raise SystemExit(f"unknown floorplan candidate {parent_floorplan_candidate_id}")
    base = Path(root) / "designs" / design / "pd" / "candidates" / "physical"
    base.mkdir(parents=True, exist_ok=True)
    cid = _next_id(base, "PD-PC")
    cdir = base / cid
    cdir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "candidate_id": cid, "kind": "physical", "design": design,
        "parent_floorplan_candidate_id": parent_floorplan_candidate_id,
        "candidate_build_id": build_id, "physical_revision": physical_revision,
        "checkpoint_path": checkpoint_path, "checkpoint_sha256": checkpoint_sha256,
        "postroute_netlist_sha256": postroute_netlist_sha256,
        "implementation_strategy": implementation_strategy or {},
        "immutable": True, "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "physical_candidate_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def derive_release(root: str | Path, design: str, parent_physical_candidate_id: str, *,
                   gds_candidate_sha256: str, streamout_config_hash: str | None = None) -> dict:
    """Derive a release candidate (PD-R) from a sealed physical candidate. The GDS bytes are
    produced + exact-byte-promoted by promote_pd_release; this records the lineage linking
    the accepted physical checkpoint to the content-addressed GDS candidate."""
    pdir = Path(root) / "designs" / design / "pd" / "candidates" / "physical" / parent_physical_candidate_id
    if not (pdir / "physical_candidate_manifest.json").is_file():
        raise SystemExit(f"unknown physical candidate {parent_physical_candidate_id}")
    base = Path(root) / "designs" / design / "pd" / "candidates" / "release"
    base.mkdir(parents=True, exist_ok=True)
    cid = _next_id(base, "PD-R")
    cdir = base / cid
    cdir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "candidate_id": cid, "kind": "release", "design": design,
        "parent_physical_candidate_id": parent_physical_candidate_id,
        "gds_candidate_sha256": gds_candidate_sha256,
        "streamout_config_hash": streamout_config_hash,
        "immutable": True, "derived_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "release_candidate_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def verify(root: str | Path, design: str, candidate_id: str, *, actual_sha: str | None = None) -> dict:
    """Verify a sealed PD candidate's manifest. If --actual-sha is given (e.g. a re-hash of the
    .enc dir or the GDS), compare to the recorded sha; else report the recorded identity.
    Cross-stage consistency is enforced by validate_pd_fanin; GDS exact-byte by promote_pd_release."""
    for kind, mname, sha_field in (
        ("floorplan", "floorplan_candidate_manifest.json", "checkpoint_sha256"),
        ("physical", "physical_candidate_manifest.json", "checkpoint_sha256"),
        ("release", "release_candidate_manifest.json", "gds_candidate_sha256"),
    ):
        mp = Path(root) / "designs" / design / "pd" / "candidates" / kind / candidate_id / mname
        if mp.is_file():
            man = json.loads(mp.read_text())
            recorded = man.get(sha_field)
            if actual_sha:
                ok = actual_sha == recorded
                return {"candidate_id": candidate_id, "kind": kind, "immutable": ok,
                        "recorded_sha256": recorded, "actual_sha256": actual_sha,
                        "reason": None if ok else "CANDIDATE_TAMPERED"}
            return {"candidate_id": candidate_id, "kind": kind, "immutable": True,
                    "recorded_sha256": recorded, "reason": None}
    return {"candidate_id": candidate_id, "immutable": False, "reason": "CANDIDATE_NOT_FOUND"}


def main() -> int:
    ap = argparse.ArgumentParser(description="PD candidate identity + lineage (floorplan/physical/release).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build-id")
    b.add_argument("--netlist-path", default=None)
    b.add_argument("--sdc-path", default=None)
    b.add_argument("--mas-path", default=None)
    b.add_argument("--top", required=True)
    b.add_argument("--pdk-tool-version", default=None)
    b.add_argument("--strategy-json", default=None)
    b.add_argument("--floorplan-intent", default=None)
    sf = sub.add_parser("seal-floorplan")
    sf.add_argument("--build-id", required=True)
    sf.add_argument("--checkpoint-path", required=True)
    sf.add_argument("--checkpoint-sha256", required=True)
    sf.add_argument("--strategy-json", default="{}")
    sp = sub.add_parser("seal-physical")
    sp.add_argument("--parent-floorplan-candidate-id", required=True)
    sp.add_argument("--build-id", required=True)
    sp.add_argument("--physical-revision", type=int, required=True)
    sp.add_argument("--checkpoint-path", required=True)
    sp.add_argument("--checkpoint-sha256", required=True)
    sp.add_argument("--postroute-netlist-sha256", default=None)
    sp.add_argument("--strategy-json", default="{}")
    dr = sub.add_parser("derive-release")
    dr.add_argument("--parent-physical-candidate-id", required=True)
    dr.add_argument("--gds-candidate-sha256", required=True)
    dr.add_argument("--streamout-config-hash", default=None)
    v = sub.add_parser("verify")
    v.add_argument("--candidate-id", required=True)
    v.add_argument("--actual-sha", default=None)
    args = ap.parse_args()

    if args.cmd == "build-id":
        print(json.dumps({"candidate_build_id": compute_build_id(
            netlist_path=args.netlist_path, sdc_path=args.sdc_path, mas_path=args.mas_path,
            top=args.top, pdk_tool_version=args.pdk_tool_version, strategy_json=args.strategy_json,
            floorplan_intent=args.floorplan_intent)}))
        return 0
    if args.cmd == "seal-floorplan":
        print(json.dumps(seal_floorplan(
            args.root, args.design, build_id=args.build_id, checkpoint_path=args.checkpoint_path,
            checkpoint_sha256=args.checkpoint_sha256,
            floorplan_strategy=json.loads(args.strategy_json or "{}")), indent=2))
        return 0
    if args.cmd == "seal-physical":
        print(json.dumps(seal_physical(
            args.root, args.design, parent_floorplan_candidate_id=args.parent_floorplan_candidate_id,
            build_id=args.build_id, physical_revision=args.physical_revision,
            checkpoint_path=args.checkpoint_path, checkpoint_sha256=args.checkpoint_sha256,
            postroute_netlist_sha256=args.postroute_netlist_sha256,
            implementation_strategy=json.loads(args.strategy_json or "{}")), indent=2))
        return 0
    if args.cmd == "derive-release":
        print(json.dumps(derive_release(
            args.root, args.design, args.parent_physical_candidate_id,
            gds_candidate_sha256=args.gds_candidate_sha256,
            streamout_config_hash=args.streamout_config_hash), indent=2))
        return 0
    if args.cmd == "verify":
        r = verify(args.root, args.design, args.candidate_id, actual_sha=args.actual_sha)
        print(json.dumps(r, indent=2))
        return 0 if r.get("immutable") else 1
    ap.error("specify build-id|seal-floorplan|seal-physical|derive-release|verify")


if __name__ == "__main__":
    raise SystemExit(main())
