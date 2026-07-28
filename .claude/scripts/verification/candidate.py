#!/home/s8/Babel/.venv/bin/python
"""candidate.py — two-level immutable verification candidate identity (refactor plan §8.3).

The prior flow overwrote stable verification paths in place and carried no candidate id, so
stale/mixed evidence from different RTL, plans, or TB revisions could be silently combined
(refactor plan §5.7/§1.1). This module gives every verification run a two-level,
content-addressed identity so any `ready-for-synth` claim binds to exactly one input set:

  rtl_candidate_id (RTL-C####)  = digest(
      normalized RTL source manifest,   # from build_source_manifest.py (its manifest_digest)
      include directories,
      defines,
      parameters,
      generated-source manifests,
      architecture freeze / ADR ids)

  verif_candidate_id (VER-C####) = digest(
      rtl_candidate_id,
      verification_profile,
      compiled plan digest,
      TB / formal source manifests,
      tool capability manifest digest,
      exclusion / waiver ledger snapshot digest)

ANY change to a source, define, parameter, property, checker, coverage model, profile, or
approved waiver ⇒ a new verif_candidate_id (§8.3). A tool re-run with identical inputs gets
a new run_tag but NEVER overwrites a prior run in place.

The numeric ids (RTL-C0001, VER-C0003) are allocated in a candidates dir exactly like
synth_candidate._next_id: they are a human-readable handle over the content digest, which
is the real identity. `seal` writes an immutable manifest dir; `verify` re-hashes the
recorded inputs and refuses a mismatch (CANDIDATE_TAMPERED).
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path


def _sha256_file(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _digest_of(obj) -> str:
    """Stable sha256 over a JSON-serializable object (sorted keys)."""
    return hashlib.sha256(json.dumps(obj, sort_keys=True).encode()).hexdigest()


def _manifest_digest_ref(path_or_digest: str | None, root: Path) -> str | None:
    """A reference may be a literal digest string (starts with a known prefix) or a path to
    a manifest JSON carrying `manifest_digest`/`manifest_digest`-like field. Returns the
    resolved digest, or None if unresolvable (caller decides fail-closed)."""
    if not path_or_digest:
        return None
    if path_or_digest.startswith(("src-", "sha256:", "b-", "cap-", "plan-", "wvr-")):
        return path_or_digest
    p = Path(path_or_digest)
    if not p.is_absolute():
        p = root / p
    if not p.is_file():
        return None
    try:
        doc = json.loads(p.read_text())
    except (json.JSONDecodeError, OSError):
        return None
    for key in ("manifest_digest", "plan_digest", "probe_id", "digest", "ledger_digest"):
        if isinstance(doc, dict) and doc.get(key):
            return doc[key]
    # Fall back to hashing the file bytes so a manifest without a self-digest still binds.
    return "file-" + (_sha256_file(p) or "")


def compute_rtl_candidate_id(*, source_manifest_digest: str, include_dirs: list[str],
                             defines: list[str], parameters: dict,
                             generated_source_digests: list[str],
                             arch_freeze_id: str | None, adr_ids: list[str]) -> str:
    """Content digest of the RTL input vector (§8.3). source_manifest_digest already folds
    in the ordered file shas + per-file digests from build_source_manifest.py; the other
    fields are included explicitly so a define/param/freeze change is visible even if the
    file set is byte-identical."""
    body = {
        "source_manifest_digest": source_manifest_digest,
        "include_dirs": sorted(include_dirs or []),
        "defines": sorted(defines or []),
        "parameters": parameters or {},
        "generated_source_digests": sorted(generated_source_digests or []),
        "arch_freeze_id": arch_freeze_id,
        "adr_ids": sorted(adr_ids or []),
    }
    return "sha256:" + _digest_of(body)


def compute_verif_candidate_id(*, rtl_candidate_id: str, verification_profile: str,
                               plan_digest: str, tb_manifest_digests: list[str],
                               capability_manifest_digest: str,
                               waiver_ledger_digest: str | None) -> str:
    """Content digest of the verification input vector layered over the RTL identity (§8.3)."""
    body = {
        "rtl_candidate_id": rtl_candidate_id,
        "verification_profile": verification_profile,
        "plan_digest": plan_digest,
        "tb_manifest_digests": sorted(tb_manifest_digests or []),
        "capability_manifest_digest": capability_manifest_digest,
        "waiver_ledger_digest": waiver_ledger_digest,
    }
    return "sha256:" + _digest_of(body)


def _candidates_base(root: str | Path, design: str, level: str) -> Path:
    # level ∈ {"rtl","verif"}
    return Path(root) / "designs" / design / "verification" / "candidates" / level


def _next_id(d: Path, prefix: str) -> str:
    """Allocate the next zero-padded id (RTL-C0001, VER-C0003). Mirrors synth_candidate._next_id."""
    existing = [p.name for p in d.glob(f"{prefix}*") if p.is_dir()]
    nums = []
    for n in existing:
        tail = n[len(prefix):]
        try:
            nums.append(int(tail))
        except ValueError:
            pass
    nxt = (max(nums) + 1) if nums else 1
    return f"{prefix}{nxt:04d}"


def _find_by_content(base: Path, mname: str, content_id: str) -> str | None:
    """If a candidate with this exact content digest was already sealed, return its numeric
    id (idempotent seal — same inputs must not mint a second RTL-C####)."""
    for cdir in base.glob("*"):
        mp = cdir / mname
        if mp.is_file():
            try:
                man = json.loads(mp.read_text())
            except (json.JSONDecodeError, OSError):
                continue
            if man.get("content_id") == content_id:
                return man.get("candidate_id")
    return None


def seal_rtl_candidate(root: str | Path, design: str, *, content_id: str, inputs: dict) -> dict:
    base = _candidates_base(root, design, "rtl")
    base.mkdir(parents=True, exist_ok=True)
    existing = _find_by_content(base, "rtl_candidate_manifest.json", content_id)
    if existing:
        return json.loads((base / existing / "rtl_candidate_manifest.json").read_text())
    cid = _next_id(base, "RTL-C")
    cdir = base / cid
    cdir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "candidate_id": cid, "level": "rtl", "design": design,
        "content_id": content_id, "inputs": inputs,
        "immutable": True, "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "rtl_candidate_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


def seal_verif_candidate(root: str | Path, design: str, *, content_id: str, inputs: dict) -> dict:
    base = _candidates_base(root, design, "verif")
    base.mkdir(parents=True, exist_ok=True)
    existing = _find_by_content(base, "verif_candidate_manifest.json", content_id)
    if existing:
        return json.loads((base / existing / "verif_candidate_manifest.json").read_text())
    cid = _next_id(base, "VER-C")
    cdir = base / cid
    cdir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "candidate_id": cid, "level": "verif", "design": design,
        "content_id": content_id, "inputs": inputs,
        "immutable": True, "sealed_at": datetime.now(timezone.utc).isoformat(),
    }
    (cdir / "verif_candidate_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


def verify_candidate(root: str | Path, design: str, candidate_id: str) -> dict:
    """Re-derive the content_id from the recorded inputs and compare to the sealed manifest.
    A mismatch = CANDIDATE_TAMPERED (someone edited the manifest inputs without re-sealing)."""
    for level, mname, recompute in (
        ("rtl", "rtl_candidate_manifest.json", _recompute_rtl),
        ("verif", "verif_candidate_manifest.json", _recompute_verif),
    ):
        mp = _candidates_base(root, design, level) / candidate_id / mname
        if mp.is_file():
            man = json.loads(mp.read_text())
            recorded = man.get("content_id")
            actual = recompute(man.get("inputs", {}))
            ok = (recorded == actual)
            return {"valid": ok, "candidate_id": candidate_id, "level": level,
                    "recorded_content_id": recorded, "actual_content_id": actual,
                    "reason": None if ok else "CANDIDATE_TAMPERED"}
    return {"valid": False, "candidate_id": candidate_id, "reason": "CANDIDATE_NOT_FOUND"}


def _recompute_rtl(inputs: dict) -> str:
    return compute_rtl_candidate_id(
        source_manifest_digest=inputs.get("source_manifest_digest", ""),
        include_dirs=inputs.get("include_dirs", []),
        defines=inputs.get("defines", []),
        parameters=inputs.get("parameters", {}),
        generated_source_digests=inputs.get("generated_source_digests", []),
        arch_freeze_id=inputs.get("arch_freeze_id"),
        adr_ids=inputs.get("adr_ids", []))


def _recompute_verif(inputs: dict) -> str:
    return compute_verif_candidate_id(
        rtl_candidate_id=inputs.get("rtl_candidate_id", ""),
        verification_profile=inputs.get("verification_profile", ""),
        plan_digest=inputs.get("plan_digest", ""),
        tb_manifest_digests=inputs.get("tb_manifest_digests", []),
        capability_manifest_digest=inputs.get("capability_manifest_digest", ""),
        waiver_ledger_digest=inputs.get("waiver_ledger_digest"))


def main() -> int:
    ap = argparse.ArgumentParser(description="Two-level verification candidate identity (§8.3).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    r = sub.add_parser("rtl-id", help="compute (and optionally seal) rtl_candidate_id")
    r.add_argument("--source-manifest", required=True, help="path to source manifest JSON or its digest")
    r.add_argument("--include-dir", action="append", default=[])
    r.add_argument("--define", action="append", default=[])
    r.add_argument("--param", action="append", default=[], help="key=value (repeatable)")
    r.add_argument("--generated-digest", action="append", default=[])
    r.add_argument("--arch-freeze-id", default=None)
    r.add_argument("--adr-id", action="append", default=[])
    r.add_argument("--seal", action="store_true")

    v = sub.add_parser("verif-id", help="compute (and optionally seal) verif_candidate_id")
    v.add_argument("--rtl-candidate-id", required=True, help="RTL-C#### or its content digest")
    v.add_argument("--profile", required=True)
    v.add_argument("--plan", required=True, help="path to compiled plan JSON or its digest")
    v.add_argument("--tb-manifest", action="append", default=[], help="TB/formal manifest path or digest (repeatable)")
    v.add_argument("--capability-manifest", required=True, help="capability manifest path or its probe_id")
    v.add_argument("--waiver-ledger", default=None, help="waiver ledger path or its digest")
    v.add_argument("--seal", action="store_true")

    s = sub.add_parser("seal", help="seal a candidate manifest from a full inputs JSON")
    s.add_argument("--level", required=True, choices=["rtl", "verif"])
    s.add_argument("--inputs-json", required=True, help="path to a JSON inputs object")

    vf = sub.add_parser("verify", help="re-hash a sealed candidate; refuse a tampered manifest")
    vf.add_argument("--candidate-id", required=True)

    args = ap.parse_args()
    root = Path(args.root).resolve()

    if args.cmd == "rtl-id":
        smd = _manifest_digest_ref(args.source_manifest, root)
        if not smd:
            print(json.dumps({"valid": False, "error": f"SOURCE_MANIFEST_UNRESOLVED: {args.source_manifest}"}))
            return 1
        params = {}
        for kv in args.param:
            if "=" not in kv:
                print(json.dumps({"valid": False, "error": f"BAD_PARAM (want key=value): {kv}"}))
                return 1
            k, val = kv.split("=", 1)
            params[k] = val
        inputs = {
            "source_manifest_digest": smd, "include_dirs": args.include_dir,
            "defines": args.define, "parameters": params,
            "generated_source_digests": args.generated_digest,
            "arch_freeze_id": args.arch_freeze_id, "adr_ids": args.adr_id,
        }
        content_id = _recompute_rtl(inputs)
        out = {"valid": True, "level": "rtl", "content_id": content_id, "inputs": inputs}
        if args.seal:
            man = seal_rtl_candidate(root, args.design, content_id=content_id, inputs=inputs)
            out["candidate_id"] = man["candidate_id"]
            out["sealed"] = True
        print(json.dumps(out, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "verif-id":
        rtl_ref = args.rtl_candidate_id
        # Resolve an RTL-C#### handle to its content_id so the verif digest binds to content.
        if rtl_ref.startswith("RTL-C"):
            mp = _candidates_base(root, args.design, "rtl") / rtl_ref / "rtl_candidate_manifest.json"
            if not mp.is_file():
                print(json.dumps({"valid": False, "error": f"RTL_CANDIDATE_NOT_FOUND: {rtl_ref}"}))
                return 1
            rtl_ref = json.loads(mp.read_text()).get("content_id", rtl_ref)
        plan_d = _manifest_digest_ref(args.plan, root)
        cap_d = _manifest_digest_ref(args.capability_manifest, root)
        wvr_d = _manifest_digest_ref(args.waiver_ledger, root) if args.waiver_ledger else None
        tb_ds = []
        for tb in args.tb_manifest:
            d = _manifest_digest_ref(tb, root)
            if not d:
                print(json.dumps({"valid": False, "error": f"TB_MANIFEST_UNRESOLVED: {tb}"}))
                return 1
            tb_ds.append(d)
        if not plan_d:
            print(json.dumps({"valid": False, "error": f"PLAN_UNRESOLVED: {args.plan}"}))
            return 1
        if not cap_d:
            print(json.dumps({"valid": False, "error": f"CAPABILITY_MANIFEST_UNRESOLVED: {args.capability_manifest}"}))
            return 1
        inputs = {
            "rtl_candidate_id": rtl_ref, "verification_profile": args.profile,
            "plan_digest": plan_d, "tb_manifest_digests": tb_ds,
            "capability_manifest_digest": cap_d, "waiver_ledger_digest": wvr_d,
        }
        content_id = _recompute_verif(inputs)
        out = {"valid": True, "level": "verif", "content_id": content_id, "inputs": inputs}
        if args.seal:
            man = seal_verif_candidate(root, args.design, content_id=content_id, inputs=inputs)
            out["candidate_id"] = man["candidate_id"]
            out["sealed"] = True
        print(json.dumps(out, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "seal":
        try:
            inputs = json.loads(Path(args.inputs_json).read_text())
        except (json.JSONDecodeError, OSError) as e:
            print(json.dumps({"valid": False, "error": f"INPUTS_UNPARSEABLE: {e}"}))
            return 1
        if args.level == "rtl":
            content_id = _recompute_rtl(inputs)
            man = seal_rtl_candidate(root, args.design, content_id=content_id, inputs=inputs)
        else:
            content_id = _recompute_verif(inputs)
            man = seal_verif_candidate(root, args.design, content_id=content_id, inputs=inputs)
        print(json.dumps({"valid": True, "candidate_id": man["candidate_id"],
                          "content_id": content_id, "level": args.level}, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "verify":
        r = verify_candidate(root, args.design, args.candidate_id)
        print(json.dumps(r, indent=2, ensure_ascii=False))
        return 0 if r.get("valid") else 1

    ap.error("specify rtl-id|verif-id|seal|verify")


if __name__ == "__main__":
    raise SystemExit(main())
