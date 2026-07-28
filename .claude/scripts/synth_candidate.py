#!/home/s8/Babel/.venv/bin/python
"""synth_candidate.py — logic/release candidate identity + immutability for synthesis.

Refactor plan §4.1/§4.18/§10.4: the prior flow overwrote canonical synth/netlist.v every
Genus iteration, so lec_match / wns_ns / netlist.v could come from three different
candidates. This module gives every candidate an immutable, content-addressed home and
splits the identity that a single `candidate_hash` could not carry:

  logic candidate (SYN-LCxxxx)  — sealed the instant Genus completes; NEVER rewritten.
                                    DFT does NOT mutate it in place.
  release candidate (SYN-RCxxxx) — what LEC/STA/power actually consume. Under
                                    architecture-readiness DFT, netlist_transform=none and
                                    the bytes are identical to the logic candidate; under
                                    production-test DFT, an immutable CHILD with
                                    parent_logic_candidate_id + a post-DFT netlist.

Identity fields (§10.4):
  candidate_build_id       — sha over the input vector that changes logic bytes:
                             RTL files+defines+includes+top+params, MAS/RTL-artifact rev,
                             SDC/constraint rev, Liberty/LEF/macro set, PDK/tool version,
                             Genus strategy, UPF inputs, blackbox policy. Evaluator
                             feedback does NOT enter build_id unless it changes an input.
  candidate_netlist_sha256 — exact netlist bytes (what evaluators consume).
  logic_candidate_id / release_candidate_id / parent_logic_candidate_id / netlist_transform.

Immutability: a sealed candidate's netlist sha is recorded in its manifest; verify() re-hashes
and refuses a mismatch (CANDIDATE_TAMPERED). The bb-hook-synthesis-candidate-immutability
hook enforces write-protection at edit time.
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
    items = sorted((str(p), _sha(p) or "missing") for p in paths)
    return hashlib.sha256(json.dumps(items).encode()).hexdigest()


def compute_build_id(*, rtl_files: list[str], defines: list[str] | None, top: str,
                     params: dict | None, constraint_revision: str | None,
                     library_set_id: str | None, strategy_json: str | None,
                     blackbox_policy: str | None, pdk_tool_version: str | None) -> str:
    """sha256 over the ordered input vector that changes logic candidate bytes/semantics
    (refactor plan §10.4). Evaluator feedback is intentionally excluded — only a strategy/
    input diff it produces changes the build_id, which lets duplicate-detection reject a
    re-run that produces the same candidate with a different decision trace."""
    rtl_set = _set_sha([Path(p) for p in rtl_files]) if rtl_files else "none"
    body = json.dumps({
        "rtl_set": rtl_set,
        "defines": sorted(defines or []),
        "top": top,
        "params": params or {},
        "constraint_revision": constraint_revision,
        "library_set_id": library_set_id,
        "strategy": strategy_json,
        "blackbox_policy": blackbox_policy,
        "pdk_tool_version": pdk_tool_version,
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


def seal_logic_candidate(root: str | Path, design: str, *, netlist_path: str,
                         build_id: str, strategy: dict, genus_report_path: str | None = None,
                         sdf_path: str | None = None) -> dict:
    """Copy the Genus netlist into an immutable logic candidate dir + write its manifest.
    The source netlist is NOT moved (the run bundle keeps its copy); the candidate copy is
    the sealed, content-addressed artifact evaluators reference."""
    netlist = Path(netlist_path)
    net_sha = _sha(netlist)
    if not net_sha:
        raise SystemExit(f"logic candidate netlist missing/empty: {netlist}")
    base = Path(root) / "designs" / design / "synthesis" / "candidates" / "logic"
    base.mkdir(parents=True, exist_ok=True)
    cid = _next_id(base, "SYN-LC")
    cdir = base / cid / "genus"
    cdir.mkdir(parents=True, exist_ok=True)
    cnet = cdir / "netlist.v"
    cnet.write_bytes(netlist.read_bytes())
    # verify exact-byte copy
    if _sha(cnet) != net_sha:
        raise SystemExit("LOGIC_CANDIDATE_COPY_HASH_MISMATCH")
    manifest = {
        "candidate_id": cid, "kind": "logic", "design": design,
        "candidate_build_id": build_id, "candidate_netlist_sha256": net_sha,
        "netlist_path": str(cnet), "source_netlist_path": str(netlist),
        "strategy": strategy, "genus_report_path": genus_report_path,
        "sdf_path": sdf_path, "immutable": True,
        "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir.parent / "logic_candidate_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def derive_release_candidate(root: str | Path, design: str, logic_candidate_id: str, *,
                             netlist_transform: str, dft_report_path: str | None = None,
                             child_netlist_path: str | None = None) -> dict:
    """Derive a release candidate from a sealed logic candidate. netlist_transform=none
    (architecture-readiness DFT) → release bytes == logic bytes (audit only, no rewrite).
    netlist_transform=dft_insertion (production DFT) → child_netlist_path required; the
    pre-DFT logic candidate stays read-only (refactor plan §4.18)."""
    if netlist_transform not in ("none", "dft_insertion"):
        raise SystemExit(f"unknown netlist_transform: {netlist_transform}")
    ldir = Path(root) / "designs" / design / "synthesis" / "candidates" / "logic" / logic_candidate_id
    lman_path = ldir / "logic_candidate_manifest.json"
    if not lman_path.is_file():
        raise SystemExit(f"unknown logic candidate {logic_candidate_id}")
    lman = json.loads(lman_path.read_text())
    logic_net = Path(lman["netlist_path"])
    logic_sha = lman["candidate_netlist_sha256"]

    base = Path(root) / "designs" / design / "synthesis" / "candidates" / "release"
    base.mkdir(parents=True, exist_ok=True)
    rid = _next_id(base, "SYN-RC")
    rdir = base / rid
    rdir.mkdir(parents=True, exist_ok=True)
    rnet = rdir / "netlist.v"

    if netlist_transform == "none":
        rnet.write_bytes(logic_net.read_bytes())
        child_sha = logic_sha
        # release bytes MUST equal logic bytes under research DFT
        if _sha(rnet) != logic_sha:
            raise SystemExit("RELEASE_CANDIDATIVE_DRIFT: research-DFT release bytes != logic bytes")
    else:  # dft_insertion
        if not child_netlist_path:
            raise SystemExit("dft_insertion requires child_netlist_path")
        rnet.write_bytes(Path(child_netlist_path).read_bytes())
        child_sha = _sha(rnet)
        if not child_sha:
            raise SystemExit("post-DFT child netlist missing/empty")

    manifest = {
        "candidate_id": rid, "kind": "release", "design": design,
        "parent_logic_candidate_id": logic_candidate_id,
        "netlist_transform": netlist_transform,
        "candidate_netlist_sha256": child_sha,
        "logic_candidate_netlist_sha256": logic_sha,
        "netlist_path": str(rnet), "dft_report_path": dft_report_path,
        "immutable": True,
        "derived_at": datetime.now(timezone.utc).isoformat(),
    }
    (rdir / "release_candidate_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def verify_immutability(root: str | Path, design: str, candidate_id: str) -> dict:
    """Re-hash a sealed candidate's netlist and compare to its manifest sha. A mismatch =
    CANDIDATE_TAMPERED — refuse promotion / fan-in."""
    for kind, mname in (("logic", "logic_candidate_manifest.json"),
                        ("release", "release_candidate_manifest.json")):
        mp = Path(root) / "designs" / design / "synthesis" / "candidates" / kind / candidate_id / mname
        if mp.is_file():
            man = json.loads(mp.read_text())
            actual = _sha(Path(man["netlist_path"]))
            ok = (actual == man["candidate_netlist_sha256"])
            return {"candidate_id": candidate_id, "kind": kind, "immutable": ok,
                    "recorded_sha256": man["candidate_netlist_sha256"], "actual_sha256": actual,
                    "reason": None if ok else "CANDIDATE_TAMPERED"}
    return {"candidate_id": candidate_id, "immutable": False, "reason": "CANDIDATE_NOT_FOUND"}


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis candidate identity + immutability.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build-id")
    b.add_argument("--rtl-file", action="append", default=[])
    b.add_argument("--define", action="append", default=[])
    b.add_argument("--top", required=True)
    b.add_argument("--constraint-revision", default=None)
    b.add_argument("--library-set-id", default=None)
    b.add_argument("--strategy-json", default=None)
    b.add_argument("--blackbox-policy", default=None)
    b.add_argument("--pdk-tool-version", default=None)
    s = sub.add_parser("seal-logic")
    s.add_argument("--netlist-path", required=True)
    s.add_argument("--build-id", required=True)
    s.add_argument("--strategy-json", default="{}")
    s.add_argument("--genus-report-path", default=None)
    s.add_argument("--sdf-path", default=None)
    d = sub.add_parser("derive-release")
    d.add_argument("--logic-candidate-id", required=True)
    d.add_argument("--netlist-transform", required=True, choices=["none", "dft_insertion"])
    d.add_argument("--dft-report-path", default=None)
    d.add_argument("--child-netlist-path", default=None)
    v = sub.add_parser("verify")
    v.add_argument("--candidate-id", required=True)
    args = ap.parse_args()
    if args.cmd == "build-id":
        print(json.dumps({"candidate_build_id": compute_build_id(
            rtl_files=args.rtl_file, defines=args.define, top=args.top, params=None,
            constraint_revision=args.constraint_revision, library_set_id=args.library_set_id,
            strategy_json=args.strategy_json, blackbox_policy=args.blackbox_policy,
            pdk_tool_version=args.pdk_tool_version)}))
        return 0
    if args.cmd == "seal-logic":
        print(json.dumps(seal_logic_candidate(
            args.root, args.design, netlist_path=args.netlist_path, build_id=args.build_id,
            strategy=json.loads(args.strategy_json or "{}"),
            genus_report_path=args.genus_report_path, sdf_path=args.sdf_path), indent=2))
        return 0
    if args.cmd == "derive-release":
        print(json.dumps(derive_release_candidate(
            args.root, args.design, args.logic_candidate_id, netlist_transform=args.netlist_transform,
            dft_report_path=args.dft_report_path, child_netlist_path=args.child_netlist_path), indent=2))
        return 0
    if args.cmd == "verify":
        r = verify_immutability(args.root, args.design, args.candidate_id)
        print(json.dumps(r, indent=2))
        return 0 if r.get("immutable") else 1
    ap.error("specify build-id|seal-logic|derive-release|verify")


if __name__ == "__main__":
    raise SystemExit(main())
