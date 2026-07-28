#!/home/s8/Babel/.venv/bin/python
"""probe_pd_capabilities.py — deterministic PD capability + Claude Code version probe.

Frozen once per PD flow at preflight and consumed by engine resolution. Skills never
silently fallback after seeing this manifest — `requested`/`actual`/`fallback_reason`
must stay visible and the evidence_grade ceiling must drop when a requested standalone
engine is unavailable (refactor plan §9.5/§13.4/§13.5).

Critical negative fixture: `command -v pvs` resolves to /usr/sbin/pvs on this server,
which is the Linux procps LVM utility — NOT Cadence Physical Verification System. A bare
basename-presence check would mis-identify it. This probe verifies realpath + a vendor
signature regex and records VENDOR_SIGNATURE_MISMATCH.

Probe order per tool (§13.4): realpath -> low-risk version signature -> vendor/product/
version regex -> (optional) sanitized help. No license endpoints or tokens are recorded.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path

# Tool -> (version args, product regex, version regex). Vendor check: a Cadence tool's
# -version output mentions the tool name + a release; /usr/sbin/pvs mentions LVM/procps.
# Version probes are best-effort with a short timeout — failure leaves version=null but
# does NOT downgrade binary presence (the plan separates binary_available from
# license_verified, §13.4).
TOOL_PROBES = {
    "innovus":   (["-version"],  re.compile(r"innovus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "genus":     (["-no_gui", "-version"], re.compile(r"genus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "conformal": (["-version"],  re.compile(r"conformal|cadence|lec", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "tempus":    (["-version"],  re.compile(r"tempus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "voltus":    (["-version"],  re.compile(r"voltus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "pegasus":   (["-version"],  re.compile(r"pegasus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "quantus":   (["-version"],  re.compile(r"quantus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "jaspergold":(["-version"],  re.compile(r"jasper|cadence", re.I), re.compile(r"(\d{4}\.\d+)")),
    "xrun":      (["-version"],  re.compile(r"xcelium|xrun|cadence", re.I), re.compile(r"(\d{2}\.\d+)")),
}
# Known system-utility basename collisions that must NEVER be identified as Cadence tools
# by basename alone. Realpath + vendor signature reject them.
SYSTEM_COLLISIONS = {
    "pvs": ("LVM", re.compile(r"lvm|procps|physical volume|vgcreate|pvcreate", re.I)),
}
VERSION_TIMEOUT_S = 8


def _sha256(path: str) -> str | None:
    p = Path(path)
    if not p.is_file():
        return None
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def _run_version(tool: str, vargs: list[str]) -> tuple[str | None, str | None]:
    """Return (combined_output, error). Best-effort; never raises."""
    try:
        p = subprocess.run([tool, *vargs], capture_output=True, text=True,
                           timeout=VERSION_TIMEOUT_S, env=os.environ.copy())
        out = (p.stdout or "") + (p.stderr or "")
        return out, None
    except FileNotFoundError:
        return None, "BINARY_NOT_FOUND"
    except subprocess.TimeoutExpired:
        return None, "VERSION_PROBE_TIMEOUT"
    except Exception as e:  # noqa: BLE001
        return None, f"VERSION_PROBE_ERROR:{type(e).__name__}"


def probe_tool(domain: str, binary: str) -> dict:
    """Probe one tool. `domain` is the harness responsibility name (the manifest key);
    `binary` is the on-disk command (Conformal LEC ships as `lec`, not `conformal`)."""
    path = shutil.which(binary)
    if not path:
        return {"available": False, "realpath": None, "version": None, "reason": "BINARY_NOT_FOUND"}
    real = str(Path(path).resolve())

    # Negative fixture: system-utility basename collision (e.g. /usr/sbin/pvs is LVM).
    if binary in SYSTEM_COLLISIONS:
        _label, sys_regex = SYSTEM_COLLISIONS[binary]
        out, _ = _run_version(binary, ["--version"])
        if out and sys_regex.search(out):
            return {"available": False, "realpath": real, "version": None,
                    "reason": "VENDOR_SIGNATURE_MISMATCH",
                    "vendor_note": f"basename collides with {_label} system utility"}

    vargs, prod_re, ver_re = TOOL_PROBES.get(domain, (["-version"], re.compile(r"cadence", re.I), re.compile(r"(\d+\.\d+)")))
    out, err = _run_version(binary, vargs)
    if out is None:
        # Binary present but version probe failed (timeout/error): still available with
        # unknown version — license/function must be checked separately by the caller.
        return {"available": True, "realpath": real, "version": None, "reason": err}
    version = None
    m = ver_re.search(out)
    if m:
        version = m.group(1)
    # Vendor signature check: if a product regex is defined and the output doesn't match
    # ANY expected token, flag the collision rather than trust the basename.
    if prod_re and not prod_re.search(out):
        return {"available": False, "realpath": real, "version": None,
                "reason": "VENDOR_SIGNATURE_MISMATCH"}
    return {"available": True, "realpath": real, "version": version, "reason": None}


# domain -> on-disk binary. Domain names are the manifest keys (engine.requested); they
# do NOT change when a standalone tool installs, so workers are named by domain.
PD_DOMAIN_TOOLS = {
    "innovus": "innovus",
    "tempus": "tempus",
    "voltus": "voltus",
    "pegasus": "pegasus",
    "quantus": "quantus",
    "conformal": "lec",   # Conformal LEC binary is `lec`, not `conformal`
    "pvs": "pvs",         # negative fixture: /usr/sbin/pvs is Linux LVM
}


def probe_qrc_techfiles() -> tuple[int, dict]:
    """Count DISTINCT QRC techfile content hashes across SS/TT/FF env bindings.

    Current ASAP7 ships one typ03 techfile reused by all three corners — so this returns
    (1, {...}) and the extraction worker must produce ONE shared parasitic set, not three
    fabricated RC corners (refactor plan §3.5/§8.3).
    """
    hashes: dict[str, str] = {}
    for var in ("BB_ASAP7_QRC_SS", "BB_ASAP7_QRC_TT", "BB_ASAP7_QRC_FF", "BB_ASAP7_QRC_TECH_FILE"):
        p = os.environ.get(var)
        if not p:
            continue
        h = _sha256(p)
        if h:
            hashes[var] = h
    unique = len(set(hashes.values()))
    return unique, hashes


def probe_claude_code() -> dict:
    """Read the Claude Code version + capability matrix. The server is 2.1.195, which
    supports nested subagents (>=2.1.172) but NOT the CLAUDE_CODE_SUBAGENT_MODEL=inherit
    precedence change (>=2.1.196). Preflight must record this so engine/model policy
    doesn't silently rely on newer-version semantics (§4.14)."""
    out, _ = _run_version("claude", ["--version"])
    version = None
    nested = False
    inherit_prec = False
    if out:
        m = re.search(r"(\d+\.\d+\.\d+)", out)
        if m:
            version = m.group(1)
            try:
                major, minor, patch = (int(x) for x in version.split("."))
                nested = (major, minor, patch) >= (2, 1, 172)
                inherit_prec = (major, minor, patch) >= (2, 1, 196)
            except ValueError:
                pass
    return {"version": version, "nested_agents": nested,
            "subagent_model_inherit_precedence": inherit_prec}


def main() -> int:
    ap = argparse.ArgumentParser(description="Probe PD + Claude Code capabilities to a frozen manifest.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--out", default=None,
                    help="output manifest path; default <root>/.claude/run_artifacts/pd_capability_manifest.json")
    ap.add_argument("--design", default=None, help="design slug; if set, default out becomes designs/<design>/pd/capability_manifest.json")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    if args.out:
        out = Path(args.out)
    elif args.design:
        out = root / "designs" / args.design / "pd" / "capability_manifest.json"
    else:
        out = root / ".claude" / "run_artifacts" / "pd_capability_manifest.json"

    eda = {domain: probe_tool(domain, binary) for domain, binary in PD_DOMAIN_TOOLS.items()}

    qrc_unique, qrc_hashes = probe_qrc_techfiles()
    probe_id = "cap-" + hashlib.sha256(
        (json.dumps(eda, sort_keys=True) + str(qrc_unique)).encode()
    ).hexdigest()[:16]

    manifest = {
        "probe_id": probe_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "claude_code": probe_claude_code(),
        "eda": eda,
        "pdk": {
            "qrc_unique_techfiles": qrc_unique,
            "qrc_techfile_hashes": qrc_hashes,
            "foundry_pv_deck": False,
        },
        "flow_mode": os.environ.get("BB_CAD_PD_FLOW_MODE", "research"),
    }

    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(json.dumps(manifest, indent=2, ensure_ascii=False))
    # Exit non-zero if a hard gate tool is unusable for ANY reason other than the documented
    # research-fallback (tempus/voltus/pegasus/quantus/pvs are EXPECTED absent/collision on
    # this box). innovus + conformal ARE required.
    required = ["innovus", "conformal"]
    blocked = [t for t in required if not eda.get(t, {}).get("available")]
    return 1 if blocked else 0


if __name__ == "__main__":
    raise SystemExit(main())
