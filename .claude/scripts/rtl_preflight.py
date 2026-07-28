#!/home/s8/Babel/.venv/bin/python
"""rtl_preflight.py — deterministic RTL-flow input freshness + readiness gate.

Frozen once per bba-guru-rtl flow at preflight. Resolves the design paths, checks the
MAS handoff freshness (a stable mas_set_id sha256 over mas.json), and confirms the
ownership + capability manifests are present. Fail-closed: a missing/stale MAS input or
a missing required manifest → status=BLOCKED_INPUT with reasons, so the coordinator
never generates RTL against a stale contract.

This is the RTL analog of synth_preflight.py — but where synth probes EDA binaries, the
RTL capability manifest is produced by a separate probe; here we only VERIFY it exists
and record the resolved input identity vector the contract stage freezes.

Probe order is deterministic and never raises on a benign miss: each input records
present/absent + a reason, and the aggregate status is BLOCKED_INPUT when any hard input
is missing/stale, else READY.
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


def _sha_file(path: Path) -> str | None:
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _design_root(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design


def resolve_paths(root: str | Path, design: str) -> dict:
    d = _design_root(root, design)
    return {
        "design_root": d,
        "mas_json": d / "mas" / "mas.json",
        "rtl_dir": d / "rtl",
        "ownership_manifest": d / "rtl" / "rtl_ownership_manifest.json",
        "capability_manifest": d / "rtl" / "capability_manifest.json",
        "state": d / "rtl" / "rtl_flow_state.json",
        "events": d / "rtl" / "events.jsonl",
    }


def compute_mas_set_id(mas_json: Path) -> str | None:
    """Stable content-addressed id for the MAS input set. sha256 over the raw mas.json
    bytes, prefixed. None when the file is absent (surfaces as BLOCKED_INPUT upstream)."""
    sha = _sha_file(mas_json)
    return ("mas-" + sha[:24]) if sha else None


def check_mas_freshness(mas_json: Path, expected_mas_set_id: str | None) -> dict:
    """Confirm mas.json exists + (optionally) matches an expected mas_set_id. A mismatch
    means the RTL flow was frozen against a different MAS than the current one → stale."""
    if not mas_json.is_file():
        return {"present": False, "mas_set_id": None, "fresh": False, "reason": "MAS_JSON_MISSING"}
    actual = compute_mas_set_id(mas_json)
    if expected_mas_set_id and actual != expected_mas_set_id:
        return {"present": True, "mas_set_id": actual, "fresh": False,
                "reason": "MAS_SET_ID_STALE", "expected_mas_set_id": expected_mas_set_id}
    return {"present": True, "mas_set_id": actual, "fresh": True, "reason": None}


def _manifest_check(path: Path, label: str) -> dict:
    if not path.is_file():
        return {"present": False, "sha256": None, "reason": f"{label}_MISSING"}
    try:
        json.loads(path.read_text())
    except (json.JSONDecodeError, OSError) as e:
        return {"present": True, "sha256": _sha_file(path), "reason": f"{label}_UNPARSEABLE:{type(e).__name__}"}
    return {"present": True, "sha256": _sha_file(path), "reason": None}


def _infer_polarity(reset_name: str | None) -> str | None:
    """Active-low iff the reset net name ends in _n / _b / n (rst_sys_n → active_low)."""
    if not reset_name:
        return None
    low = reset_name.lower()
    if low.endswith(("_n", "_b")) or low.endswith("n") and "rst" in low:
        return "active_low"
    return "active_high"


def extract_clock_reset_domains(mas: dict) -> list[dict]:
    """Deterministically project mas clock domains → the contract's clock_reset_domains[] shape.

    Bridges the three MAS shapes seen in real designs (Gap D):
      * H0-H6 (gpgpu_chiplets 2026-07-15+) — clock_plan.domains[] with `reset` inline;
      * Legacy gpgpu — flat clock_domains[] with `reset` inline;
      * Legacy chiplet_example — flat clock_domains[] + sibling reset_domains[].
    Async grouping is read from io_timing.asynchronous_clock_groups[] when present; a clock in no
    listed group is its own async group (nominal same-frequency roots are NOT assumed synchronous).
    Pure + total: unknown fields become null, never fabricated.
    """
    # clock_plan.domains (H0-H6) takes priority over legacy clock_domains
    clocks = mas.get("clock_domains") or []
    clock_plan = mas.get("clock_plan")
    if isinstance(clock_plan, dict) and clock_plan.get("domains"):
        clocks = clock_plan["domains"]
    # reset_domains sidecar (chiplet_example shape). Two encodings seen:
    #   * list[dict] keyed by clock/domain/name;
    #   * list[str] positionally parallel to clock_domains (reset_domains[i] ↔ clock_domains[i]).
    raw_resets = mas.get("reset_domains") or []
    reset_by_key: dict[str, dict] = {}
    reset_by_pos: list[str] = []
    for r in raw_resets:
        if isinstance(r, dict):
            for k in ("clock", "domain", "name"):
                if r.get(k):
                    reset_by_key[str(r[k])] = r
        elif isinstance(r, str):
            reset_by_pos.append(r)
    # positional bridge only when the two lists line up 1:1 (avoids mis-pairing on length mismatch)
    positional = reset_by_pos if len(reset_by_pos) == len(clocks) else []
    # async groups from io_timing (a clock may appear in one group)
    async_of: dict[str, str] = {}
    iot = mas.get("io_timing") or {}
    for gi, grp in enumerate(iot.get("asynchronous_clock_groups") or []):
        members = grp.get("clocks") if isinstance(grp, dict) else grp
        gid = (grp.get("name") if isinstance(grp, dict) else None) or f"async_grp_{gi}"
        for c in (members or []):
            async_of[str(c)] = gid

    out: list[dict] = []
    for i, c in enumerate(clocks):
        if not isinstance(c, dict):
            continue
        name = c.get("name")
        reset = c.get("reset")
        if not reset and name in reset_by_key:
            rd = reset_by_key[name]
            reset = rd.get("reset") or rd.get("net") or rd.get("name")
        if not reset and positional:
            reset = positional[i]
        out.append({
            "name": name,
            "freq_mhz": c.get("freq_mhz"),
            "group": c.get("group") or c.get("owner_module"),
            # each clock is its own async group unless io_timing explicitly groups it as synchronous
            "async_group": async_of.get(str(name), name),
            "reset": reset,
            "polarity": _infer_polarity(reset),
        })
    return out


def run(root: str | Path, design: str, *, expected_mas_set_id: str | None = None,
        require_ownership: bool = True, require_capability: bool = True,
        out: str | Path | None = None) -> dict:
    """Run the preflight. Fail-closed aggregate: BLOCKED_INPUT if any hard input is
    missing/stale, else READY."""
    paths = resolve_paths(root, design)
    mas = check_mas_freshness(paths["mas_json"], expected_mas_set_id)
    ownership = _manifest_check(paths["ownership_manifest"], "OWNERSHIP_MANIFEST")
    capability = _manifest_check(paths["capability_manifest"], "CAPABILITY_MANIFEST")

    blockers: list[str] = []
    if not mas["fresh"]:
        blockers.append(mas["reason"] or "MAS_NOT_FRESH")
    if require_ownership and not ownership["present"]:
        blockers.append(ownership["reason"] or "OWNERSHIP_MANIFEST_MISSING")
    if require_capability and not capability["present"]:
        blockers.append(capability["reason"] or "CAPABILITY_MANIFEST_MISSING")

    status = "READY" if not blockers else "BLOCKED_INPUT"
    body = {
        "mas": mas, "ownership_manifest": ownership, "capability_manifest": capability,
    }
    preflight_id = "pf-" + hashlib.sha256(
        json.dumps(body, sort_keys=True, default=str).encode()).hexdigest()[:16]

    manifest = {
        "preflight_id": preflight_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "design": design,
        "root": str(Path(root).resolve()),
        "status": status,
        "blockers": blockers,
        "mas_set_id": mas["mas_set_id"],
        "resolved_paths": {k: str(v) for k, v in paths.items()},
        "inputs": body,
    }

    if out:
        outp = Path(out)
    else:
        outp = paths["rtl_dir"] / "rtl_preflight.json"
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    manifest["_written_to"] = str(outp)
    return manifest


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL flow preflight: MAS freshness + manifest readiness.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="run the preflight and write rtl_preflight.json")
    r.add_argument("--expected-mas-set-id", default=None,
                   help="if set, MAS is stale unless its computed id matches this")
    r.add_argument("--no-require-ownership", action="store_true",
                   help="do not block when the ownership manifest is absent")
    r.add_argument("--no-require-capability", action="store_true",
                   help="do not block when the capability manifest is absent")
    r.add_argument("--out", default=None)

    cr = sub.add_parser("clock-reset",
                        help="project mas.clock_domains → contract clock_reset_domains[] (Gap-D bridge)")
    cr.add_argument("--out", default=None)
    args = ap.parse_args()

    if args.cmd == "run":
        m = run(args.root, args.design, expected_mas_set_id=args.expected_mas_set_id,
                require_ownership=not args.no_require_ownership,
                require_capability=not args.no_require_capability, out=args.out)
        print(json.dumps(m, indent=2, ensure_ascii=False))
        return 0 if m["status"] == "READY" else 1

    if args.cmd == "clock-reset":
        mas_json = resolve_paths(args.root, args.design)["mas_json"]
        if not mas_json.is_file():
            print(json.dumps({"status": "BLOCKED_INPUT", "reason": "MAS_JSON_MISSING",
                              "clock_reset_domains": []}, indent=2))
            return 1
        domains = extract_clock_reset_domains(json.loads(mas_json.read_text()))
        payload = {"status": "OK", "design": args.design, "count": len(domains),
                   "clock_reset_domains": domains}
        if args.out:
            outp = Path(args.out)
            outp.parent.mkdir(parents=True, exist_ok=True)
            outp.write_text(json.dumps(payload, indent=2, ensure_ascii=False))
            payload["_written_to"] = str(outp)
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 0

    ap.error("specify run")


if __name__ == "__main__":
    raise SystemExit(main())
