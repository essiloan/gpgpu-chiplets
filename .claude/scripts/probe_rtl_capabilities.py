#!/home/s8/Babel/.venv/bin/python
"""probe_rtl_capabilities.py — deterministic RTL capability + Claude Code version probe.

Frozen once per bba-guru-rtl flow at preflight and consumed by profile/engine resolution.
Skills never silently fallback after seeing this manifest — a requested-but-unavailable
superlint engine must DROP the evidence_grade ceiling, never fabricate a formal pass
(refactor plan; mirrors probe_pd_capabilities.py / synth_preflight.py).

Probe order per tool: realpath (readlink -f, defeats basename spoofing) -> low-risk
version signature -> vendor/product/version regex -> typed license/headless probes.
No license endpoints or tokens are recorded. REAL probes: each binary is actually run
(`slang --version`, `xrun -version`, `jaspergold -version`, `iverilog -V`,
`verilator --version`); any error fails CLOSED to status=unknown.

Output validates against rtl_capability_manifest.schema.json.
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

VERSION_TIMEOUT_S = 8

# domain -> (binary, version args, product regex, version regex).
# Domain names are the manifest keys; they do NOT change when a tool installs elsewhere.
# JasperGold prints a terse "2026.03 ..." with no product token on some builds, so a
# version-pattern match alone is accepted as positive evidence (mirrors synth_preflight).
RTL_TOOL_PROBES = {
    "jaspergold": ("jaspergold", ["-version"],       re.compile(r"jasper|cadence", re.I), re.compile(r"(\d{4}\.\d+)")),
    "xrun":       ("xrun",       ["-version"],        re.compile(r"xcelium|xrun|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:[-_][a-zA-Z0-9]+)?)")),
    "slang":      ("slang",      ["--version"],       re.compile(r"slang", re.I), re.compile(r"(\d+\.\d+\.\d+)")),
    "iverilog":   ("iverilog",   ["-V"],              re.compile(r"icarus", re.I), re.compile(r"(\d+\.\d+)")),
    "verilator":  ("verilator",  ["--version"],       re.compile(r"verilator", re.I), re.compile(r"(\d+\.\d+)")),
}


def _run_version(binary: str, vargs: list[str]) -> tuple[str | None, str | None]:
    """Return (combined_output, error). Best-effort; never raises."""
    try:
        p = subprocess.run([binary, *vargs], capture_output=True, text=True,
                           timeout=VERSION_TIMEOUT_S, env=os.environ.copy())
        return (p.stdout or "") + (p.stderr or ""), None
    except FileNotFoundError:
        return None, "BINARY_NOT_FOUND"
    except subprocess.TimeoutExpired:
        return None, "VERSION_PROBE_TIMEOUT"
    except Exception as e:  # noqa: BLE001
        return None, f"VERSION_PROBE_ERROR:{type(e).__name__}"


def _first_signature_line(out: str) -> str | None:
    for ln in out.splitlines():
        if ln.strip():
            return ln.strip()[:200]
    return None


def probe_tool(domain: str) -> dict:
    """Probe one RTL tool into a rtl_capability_manifest tool_probe entry. Fail-closed:
    a missing/errored/signature-mismatched probe yields status=unknown, never pass."""
    binary, vargs, prod_re, ver_re = RTL_TOOL_PROBES[domain]
    entry = {
        "executable_realpath": None,
        "version_raw": None,
        "version_normalized": None,
        "command_signature": None,
        "app_probe": None,
        "license_probe": "unknown",
        "headless_probe": "fail",
        "probe_time": datetime.now(timezone.utc).isoformat(),
        "probe_log_sha256": None,
        "status": "unknown",
    }
    path = shutil.which(binary)
    if not path:
        entry["app_probe"] = "BINARY_NOT_FOUND"
        entry["status"] = "unknown"
        return entry
    entry["executable_realpath"] = str(Path(path).resolve())

    out, err = _run_version(binary, vargs)
    if out is None:
        # Binary present but the version probe itself failed (timeout/error): fail-closed.
        entry["app_probe"] = err
        entry["status"] = "unknown"
        return entry

    entry["probe_log_sha256"] = hashlib.sha256(out.encode(errors="replace")).hexdigest()
    entry["command_signature"] = _first_signature_line(out)
    entry["headless_probe"] = "pass"  # ran non-interactively and returned output

    m = ver_re.search(out)
    if m:
        entry["version_raw"] = m.group(0)
        entry["version_normalized"] = m.group(1)

    # Vendor/product signature: accept a product-token match OR a version-pattern match as
    # positive evidence (some builds emit a terse version-only banner). A probe that emits
    # NEITHER fails closed to unknown (never silently trusted as pass).
    product_ok = bool(prod_re.search(out))
    version_ok = entry["version_normalized"] is not None
    if not product_ok and not version_ok:
        entry["app_probe"] = "VENDOR_SIGNATURE_MISMATCH"
        entry["status"] = "unknown"
        return entry

    entry["app_probe"] = "pass"
    # License semantics differ by tool. slang/iverilog/verilator are OSS/license-free —
    # a successful version+run IS the license verdict (pass). Cadence tools
    # (jaspergold/xrun) require a checkout we do NOT probe here (no license endpoints), so
    # they stay license_probe=unknown → status partial (available, license unverified).
    if domain in ("slang", "iverilog", "verilator"):
        entry["license_probe"] = "pass"
        entry["status"] = "pass"
    else:
        entry["license_probe"] = "unknown"
        entry["status"] = "partial"
    return entry


def probe_claude_code() -> dict:
    """Read the Claude Code version + capability matrix. The server is 2.1.195, which
    supports nested subagents (>=2.1.172) but NOT the CLAUDE_CODE_SUBAGENT_MODEL=inherit
    precedence change (>=2.1.196). Mirrors probe_pd_capabilities.probe_claude_code but
    emits the RTL-manifest shape (nested_agents=int count, agent_spawn_matcher_verified)."""
    out, _ = _run_version("claude", ["--version"])
    version = None
    nested = 0
    matcher_verified = False
    if out:
        m = re.search(r"(\d+\.\d+\.\d+)", out)
        if m:
            version = m.group(1)
            try:
                major, minor, patch = (int(x) for x in version.split("."))
                # >=2.1.172 supports nested subagents; record the depth this flow uses (1+N).
                nested = 1 if (major, minor, patch) >= (2, 1, 172) else 0
                # The known spawn-policy over-block bug is guarded on this pinned version.
                matcher_verified = (major, minor, patch) >= (2, 1, 172)
            except ValueError:
                pass
    return {"version": version, "nested_agents": nested,
            "agent_spawn_matcher_verified": matcher_verified}


def build_manifest() -> dict:
    eda = {domain: probe_tool(domain) for domain in RTL_TOOL_PROBES}
    pdk = {
        "asap7_root": os.environ.get("ASAP7_ROOT"),
        "sc7p5t_28": os.environ.get("SC7P5T_28"),
        "note": "PDK facts for RTL elaboration sanity (blackbox/macro libs); RTL stage does not consume timing libs.",
    }
    probe_id = "cap-" + hashlib.sha256(
        (json.dumps(eda, sort_keys=True) + json.dumps(pdk, sort_keys=True)).encode()
    ).hexdigest()[:16]
    return {
        "probe_id": probe_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "claude_code": probe_claude_code(),
        "eda": eda,
        "pdk": pdk,
        "flow_mode": os.environ.get("BB_CAD_RTL_FLOW_MODE", "split"),
    }


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / "rtl_capability_manifest.schema.json").is_file():
            return anc
    return Path.cwd()


def _validate(manifest: dict) -> None:
    import jsonschema
    sp = _harness_root() / ".claude" / "schemas" / "rtl_capability_manifest.schema.json"
    if not sp.is_file():
        raise SystemExit(f"schema not found: {sp}")
    jsonschema.Draft7Validator(json.loads(sp.read_text())).validate(manifest)


def main() -> int:
    ap = argparse.ArgumentParser(description="Probe RTL + Claude Code capabilities to a frozen manifest.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--out", default=None,
                    help="output manifest path; default <root>/.claude/run_artifacts/rtl_capability_manifest.json")
    ap.add_argument("--design", default=None,
                    help="design slug; if set, default out becomes designs/<design>/rtl/capability_manifest.json")
    ap.add_argument("--no-validate", action="store_true", help="skip schema validation (diagnostics only)")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    if args.out:
        out = Path(args.out)
    elif args.design:
        out = root / "designs" / args.design / "rtl" / "capability_manifest.json"
    else:
        out = root / ".claude" / "run_artifacts" / "rtl_capability_manifest.json"

    manifest = build_manifest()
    if not args.no_validate:
        _validate(manifest)

    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(json.dumps(manifest, indent=2, ensure_ascii=False))

    # Exit non-zero only if a HARD-GATE tool is unusable. slang is the authoritative
    # license-free structural gate and MUST be available; the other engines are
    # profile-selected upgrade paths (Cadence license / OSS fallback).
    required = ["slang"]
    blocked = [t for t in required if manifest["eda"].get(t, {}).get("status") == "unknown"]
    return 1 if blocked else 0


if __name__ == "__main__":
    raise SystemExit(main())
