#!/home/s8/Babel/.venv/bin/python
"""synth_preflight.py — deterministic synthesis capability + Claude Code version probe.

Frozen once per synthesis flow at preflight and consumed by engine/profile resolution.
Skills never silently fallback after seeing this manifest — requested/actual/
engine_capability_status must stay visible and the evidence_grade ceiling must drop
when a requested engine is wrapper-only/unavailable (refactor plan §3.4/§4.20/§6.10).

CRITICAL negative fixture: the on-disk `joules` wrapper exists but `joules -version`
returns `TOOL: xrun(64) 26.03-a081` — an Xcelium signature, NOT a Joules product
signature. A bare basename-presence check would mis-identify it as an available Joules
power engine. This probe records engine_capability_status=wrapper-only for joules so
the power worker never selects it without a real feature/license/command smoke. This
is the synthesis analog of PD's /usr/sbin/pvs=LVM collision (probe_pd_capabilities.py).

Probe order per tool (refactor plan §4.20): realpath -> low-risk version signature ->
vendor/product/version regex. No license endpoints or tokens are recorded.
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path

# domain -> on-disk binary. Domain names are the manifest keys (engine.requested);
# they do NOT change when a standalone tool installs.
SYNTH_DOMAIN_TOOLS = {
    "genus": "genus",
    "jaspergold": "jaspergold",
    "lec": "lec",            # Conformal LEC binary is `lec`, not `conformal`
    "innovus": "innovus",
    "joules": "joules",      # negative fixture: wrapper resolves to Xcelium signature
    "modus": "modus",
    "tempus": "tempus",
}

# domain -> (version args, product regex, version regex). A real Cadence tool's
# -version output mentions the product name + a release.
TOOL_PROBES = {
    "genus":       (["-no_gui", "-version"], re.compile(r"genus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "jaspergold":  (["-version"], re.compile(r"jasper|cadence", re.I), re.compile(r"(\d{4}\.\d+)")),
    "lec":         (["-version"], re.compile(r"conformal|cadence|lec", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "innovus":     (["-version"], re.compile(r"innovus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "modus":       (["-version"], re.compile(r"modus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
    "tempus":      (["-version"], re.compile(r"tempus|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_]s?\d+)?)")),
}
VERSION_TIMEOUT_S = 8
XCELIMUM_SIG = re.compile(r"xcelium|xrun\b", re.I)
JULES_SIG = re.compile(r"\bjoules\b", re.I)


def _run_version(tool: str, vargs: list[str]) -> tuple[str | None, str | None]:
    """Return (combined_output, error). Best-effort; never raises."""
    try:
        p = subprocess.run([tool, *vargs], capture_output=True, text=True,
                           timeout=VERSION_TIMEOUT_S, env=os.environ.copy())
        return (p.stdout or "") + (p.stderr or ""), None
    except FileNotFoundError:
        return None, "BINARY_NOT_FOUND"
    except subprocess.TimeoutExpired:
        return None, "VERSION_PROBE_TIMEOUT"
    except Exception as e:  # noqa: BLE001
        return None, f"VERSION_PROBE_ERROR:{type(e).__name__}"


def probe_tool(domain: str, binary: str) -> dict:
    """Probe one tool. Returns the manifest entry with engine_capability_status."""
    path = shutil.which(binary)
    if not path:
        return {"available": False, "realpath": None, "version": None,
                "reason": "BINARY_NOT_FOUND", "engine_capability_status": "unavailable"}
    real = str(Path(path).resolve())

    vargs, prod_re, ver_re = TOOL_PROBES.get(domain, (["-version"], re.compile(r"cadence", re.I), re.compile(r"(\d+\.\d+)")))
    out, err = _run_version(binary, vargs)
    if out is None:
        # Binary present but version probe failed (timeout/error): available with
        # unknown version, license/feature still unverified.
        return {"available": True, "realpath": real, "version": None, "reason": err,
                "engine_capability_status": "license-unverified"}
    version = None
    m = ver_re.search(out)
    if m:
        version = m.group(1)
    # Vendor signature: a mismatch is flagged ONLY when there is no product token AND no
    # version-pattern match. A version-pattern match alone is positive evidence the tool
    # responded with a sane Cadence-style release — some builds emit a terse string with no
    # product name (jaspergold here prints "2026.03 FCS 64 bits"). The system-utility
    # collision case (e.g. /usr/sbin/pvs=LVM) emits NEITHER a Cadence product token NOR a
    # Cadence version pattern, so it still fails closed. The joules wrapper→Xcelium case is
    # handled separately by probe_joules (affirmative different-product signature).
    if prod_re and not prod_re.search(out) and version is None:
        return {"available": False, "realpath": real, "version": None,
                "reason": "VENDOR_SIGNATURE_MISMATCH", "engine_capability_status": "signature-mismatch"}
    return {"available": True, "realpath": real, "version": version, "reason": None,
            "engine_capability_status": "available"}


def probe_joules() -> dict:
    """The documented negative fixture. `joules -version` on this server returns an
    Xcelium/xrun signature, not a Joules product signature. Record wrapper-only so the
    power worker never selects Joules without a feature/license/command smoke."""
    path = shutil.which("joules")
    if not path:
        return {"available": False, "realpath": None, "version": None,
                "reason": "BINARY_NOT_FOUND", "engine_capability_status": "unavailable"}
    real = str(Path(path).resolve())
    out, _ = _run_version("joules", ["-version"])
    out_text = out or ""
    has_xcelium = bool(XCELIMUM_SIG.search(out_text))
    has_joules = bool(JULES_SIG.search(out_text))
    # the wrapper-only case: xrun/xcelium signature present, joules product token absent
    if has_xcelium and not has_joules:
        xver = None
        m = re.search(r"(\d{2}\.\d+(?:[-_][a-zA-Z0-9]+)?)", out_text)
        if m:
            xver = m.group(1)
        return {"available": False, "realpath": real, "version": xver,
                "reason": "WRAPPER_ONLY_XCELERIUM_SIGNATURE", "engine_capability_status": "wrapper-only",
                "signature_note": "joules -version returns an Xcelium/xrun signature; Joules product/feature/license not verified"}
    if has_joules:
        # product signature present — still license-unverified until a real smoke
        return {"available": True, "realpath": real, "version": None, "reason": None,
                "engine_capability_status": "license-unverified",
                "signature_note": "Joules product signature present; feature/license/command smoke still required before selection"}
    return {"available": False, "realpath": real, "version": None,
            "reason": "VERSION_PROBE_UNEXPECTED", "engine_capability_status": "signature-mismatch"}


def probe_claude_code() -> dict:
    """Server is 2.1.195: nested subagents supported (>=2.1.172); CLAUDE_CODE_SUBAGENT_MODEL
    inherit precedence NOT yet (>=2.1.196)."""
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


def probe_asap7_time_unit() -> dict:
    """ASAP7 7.5-track NLDM Liberty declares `time_unit : "1ps"` — Genus/STA parsers
    MUST convert native ps slack to ns (÷1000), not write the raw value into *_ns fields
    (refactor plan §4.22). Best-effort grep of the liberty; falls back to the documented
    '1ps' when the file is unreachable."""
    lib_root = os.environ.get("SC7P5T_28") or os.environ.get("ASAP7_ROOT")
    declared = None
    lib_path = None
    if lib_root:
        candidates = []
        for pat in ("**/*.lib", "*.lib"):
            candidates.extend(glob.glob(os.path.join(lib_root, "asap7sc7p5t_28", pat), recursive=True))
            candidates.extend(glob.glob(os.path.join(lib_root, pat), recursive=True))
        for c in candidates:
            try:
                txt = Path(c).read_text(errors="replace")
            except OSError:
                continue
            m = re.search(r'time_unit\s*:\s*"([^"]+)"', txt)
            if m:
                declared = m.group(1)
                lib_path = c
                break
    return {"time_unit": declared or "1ps", "probed_lib": lib_path,
            "note": "ASAP7 NLDM declares 1ps; parsers convert to ns. Unknown/conflicting unit → fail-closed."}


def main() -> int:
    ap = argparse.ArgumentParser(description="Probe synthesis + Claude Code capabilities to a frozen manifest.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--out", default=None,
                    help="output manifest path; default <root>/.claude/run_artifacts/synthesis_capability_manifest.json")
    ap.add_argument("--design", default=None,
                    help="design slug; if set, default out becomes designs/<design>/synthesis/capability_manifest.json")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    if args.out:
        out = Path(args.out)
    elif args.design:
        out = root / "designs" / args.design / "synthesis" / "capability_manifest.json"
    else:
        out = root / ".claude" / "run_artifacts" / "synthesis_capability_manifest.json"

    eda: dict[str, dict] = {}
    for domain, binary in SYNTH_DOMAIN_TOOLS.items():
        if domain == "joules":
            eda[domain] = probe_joules()
        else:
            eda[domain] = probe_tool(domain, binary)

    pdk = {"time_unit": probe_asap7_time_unit()}

    probe_id = "cap-" + hashlib.sha256(
        (json.dumps(eda, sort_keys=True) + json.dumps(pdk, sort_keys=True)).encode()
    ).hexdigest()[:16]

    manifest = {
        "probe_id": probe_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "claude_code": probe_claude_code(),
        "eda": eda,
        "pdk": pdk,
        "flow_mode": os.environ.get("BB_CAD_SYNTH_FLOW_MODE", "research"),
    }

    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(json.dumps(manifest, indent=2, ensure_ascii=False))

    # Exit non-zero only if a HARD-GATE tool is unusable. genus + lec + innovus +
    # jaspergold are required for the synthesis flow; joules/modus/tempus are EXPECTED
    # absent/wrapper-only on this box (research fallbacks / upgrade paths).
    required = ["genus", "lec", "innovus", "jaspergold"]
    blocked = [t for t in required if not eda.get(t, {}).get("available")]
    return 1 if blocked else 0


if __name__ == "__main__":
    raise SystemExit(main())
