#!/home/s8/Babel/.venv/bin/python
"""probe_capabilities.py — verification capability manifest (refactor plan §10.2/§15.x).

Frozen once per verification flow at the env stage. Engine/profile resolution consumes this
manifest and NEVER silently falls back after seeing it: requested/actual/license_status and
the smoke result stay visible (refactor plan §6.10/§8.2). "binary exists" != "qualified" —
each tool is probed for a real return code + a product signature.

Server ground truth (refactor plan §4.1, re-probed live here):
  xrun         Xcelium 26.03-a081 (Cadence)      — on PATH
  jg           JasperGold 2026.03 FCS            — on PATH
  verilator    5.050 (OSS)  at /home/s8/.local/bin/verilator          — coverage backend
  verilator_coverage 5.050  at /home/s8/.local/bin/verilator_coverage — coverage merge
  iverilog/vvp 13.0 (OSS)   at /home/s8/.local/bin                     — directed smoke
  imc          EXPECTED ABSENT  → recorded not_found; NEVER fabricated.

IMC-absent policy: when imc is not_found, Verilator becomes the coverage backend
(line/branch/toggle via verilator_coverage) — this is a recorded fact in the manifest, not
a silent language switch (refactor plan §5.8/§15.3). Native OSS tools are pinned to the
`s8` realpaths under /home/s8/.local/bin; a PATH-first Verilator/Icarus that resolves
elsewhere is flagged NATIVE_PATH_MISMATCH (refactor plan §15.5/§15.6).

Conforms to verification_capability_manifest.schema.json (tools[]: tool, resolved_path,
version, app, license_status ∈ checked-out|denied|not_required|unknown, smoke.status ∈
passed|failed|not_available).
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

VERSION_TIMEOUT_S = 15

# Pinned native OSS realpaths (refactor plan §15.5/§15.6). A resolved binary whose realpath
# is NOT under this prefix is a policy mismatch, not a silent accept.
NATIVE_PREFIX = "/home/s8/.local"

# domain -> (binary, version_args, product_signature_regex, version_regex, license_kind)
# license_kind: cadence tools check out a license at real invocation; the version probe is
# recorded as not_required for OSS and unknown for Cadence (a real checkout is proven by the
# per-backend smoke job the env worker runs separately, not by --version).
TOOL_PROBES = {
    "xrun":               ("xrun",               ["-version"],      re.compile(r"xcelium|xrun|cadence", re.I), re.compile(r"(\d{2}\.\d+(?:-[a-z]?\d+)?)"), "cadence"),
    "jaspergold":         ("jg",                 ["-version"],      re.compile(r"jasper|cadence|\bFCS\b", re.I), re.compile(r"(\d{4}\.\d+)"),                "cadence"),
    "imc":                ("imc",                ["-version"],      re.compile(r"imc|incisive|cadence", re.I),  re.compile(r"(\d{2}\.\d+)"),                "cadence"),
    "verilator":          ("verilator",          ["--version"],     re.compile(r"verilator", re.I),             re.compile(r"(\d+\.\d+)"),                  "oss"),
    "verilator_coverage": ("verilator_coverage", ["--version"],     re.compile(r"verilator", re.I),             re.compile(r"(\d+\.\d+)"),                  "oss"),
    "iverilog":           ("iverilog",           ["-V"],            re.compile(r"icarus|verilog", re.I),        re.compile(r"(\d+\.\d+)"),                  "oss"),
    "vvp":                ("vvp",                ["-V"],            re.compile(r"icarus|vvp|verilog", re.I),    re.compile(r"(\d+\.\d+)"),                  "oss"),
}

# Which tools MUST resolve to the pinned native prefix.
NATIVE_PINNED = {"verilator", "verilator_coverage", "iverilog", "vvp"}


def _binary_digest(real: str | None) -> str | None:
    """sha256 of the resolved binary for provenance — so the manifest records WHICH bytes
    answered the probe, not merely that a name resolved. Bounded read; never raises."""
    if not real:
        return None
    try:
        p = Path(real)
        if not p.is_file():
            return None
        h = hashlib.sha256()
        with p.open("rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                h.update(chunk)
        return h.hexdigest()
    except OSError:
        return None


def _run_version(binary: str, vargs: list[str]) -> tuple[str | None, int | None, str | None]:
    """Return (combined_output, return_code, error). Best-effort; never raises."""
    try:
        p = subprocess.run([binary, *vargs], capture_output=True, text=True,
                           timeout=VERSION_TIMEOUT_S, env=os.environ.copy())
        out = (p.stdout or "") + (p.stderr or "")
        return out, p.returncode, None
    except FileNotFoundError:
        return None, None, "BINARY_NOT_FOUND"
    except subprocess.TimeoutExpired:
        return None, None, "VERSION_PROBE_TIMEOUT"
    except Exception as e:  # noqa: BLE001
        return None, None, f"VERSION_PROBE_ERROR:{type(e).__name__}"


def probe_tool(domain: str) -> dict:
    binary, vargs, prod_re, ver_re, license_kind = TOOL_PROBES[domain]
    path = shutil.which(binary)
    if not path:
        # IMC is EXPECTED absent — record not_found, never fabricate a version/selectable.
        return {
            "tool": domain, "resolved_path": None, "version": None, "app": None,
            "license_status": "unknown", "probe_rc": None,
            "smoke": {"status": "not_available", "evidence_path": None,
                      "proof_summary": "BINARY_NOT_FOUND"},
            "selectable": False, "reason": "BINARY_NOT_FOUND",
        }
    real = str(Path(path).resolve())

    # Native-tool path pinning (refactor plan §15.5/§15.6).
    native_mismatch = None
    if domain in NATIVE_PINNED and not real.startswith(NATIVE_PREFIX):
        native_mismatch = f"NATIVE_PATH_MISMATCH: {real} not under {NATIVE_PREFIX}"

    out, rc, err = _run_version(binary, vargs)
    version = None
    app = None
    if out:
        m = ver_re.search(out)
        if m:
            version = m.group(1)
        # capture a short product signature line for wrapper/collision guarding
        pm = prod_re.search(out)
        if pm:
            # take the line containing the signature match
            for ln in out.splitlines():
                if prod_re.search(ln):
                    app = ln.strip()[:120]
                    break

    signature_ok = bool(out and prod_re.search(out))
    reason = None
    selectable = True
    if err:
        selectable = False
        reason = err
    elif not signature_ok:
        selectable = False
        reason = "VENDOR_SIGNATURE_MISMATCH"
    if native_mismatch:
        selectable = False
        reason = native_mismatch

    license_status = "not_required" if license_kind == "oss" else "unknown"

    return {
        "tool": domain, "resolved_path": real, "version": version, "app": app,
        "binary_sha256": _binary_digest(real),
        "license_status": license_status, "probe_rc": rc,
        "smoke": {"status": "not_available", "evidence_path": None,
                  "proof_summary": "version-probe-only (real checkout proven by env-stage smoke)"},
        "selectable": selectable, "reason": reason,
    }


def probe_claude_code() -> dict:
    out, _, _ = _run_version("claude", ["--version"])
    version = None
    nested = False
    inherit_prec = False
    if out:
        m = re.search(r"(\d+\.\d+\.\d+)", out)
        if m:
            version = m.group(1)
            try:
                parts = tuple(int(x) for x in version.split("."))
                nested = parts >= (2, 1, 172)
                inherit_prec = parts >= (2, 1, 196)
            except ValueError:
                pass
    return {"version": version, "nested_agents": nested,
            "subagent_model_inherit_precedence": inherit_prec}


def build_manifest() -> dict:
    tools = [probe_tool(d) for d in TOOL_PROBES]
    imc = next((t for t in tools if t["tool"] == "imc"), None)
    verilator = next((t for t in tools if t["tool"] == "verilator"), None)
    imc_available = bool(imc and imc.get("selectable"))
    # IMC-absent -> Verilator is the coverage backend (recorded fact, §5.8/§15.3).
    coverage_backend = "xcelium-imc" if imc_available else (
        "verilator" if (verilator and verilator.get("selectable")) else "none")

    probe_id = "cap-" + hashlib.sha256(
        json.dumps(tools, sort_keys=True).encode()
    ).hexdigest()[:16]

    return {
        "schema_version": "1.0",
        "probe_id": probe_id,
        "probed_at": datetime.now(timezone.utc).isoformat(),
        "claude_code": probe_claude_code(),
        "tools": tools,
        "coverage_backend": coverage_backend,
        "imc_available": imc_available,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Probe verification capabilities to a frozen manifest (§10.2).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default=None,
                    help="if set, default out = designs/<design>/verification/capability_manifest.json")
    ap.add_argument("--out", default=None)
    args = ap.parse_args()
    root = Path(args.root).resolve()
    if args.out:
        out = Path(args.out)
    elif args.design:
        out = root / "designs" / args.design / "verification" / "capability_manifest.json"
    else:
        out = root / ".claude" / "run_artifacts" / "verification_capability_manifest.json"

    manifest = build_manifest()
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))

    # A valid probe always emits a manifest. The exit code reports whether a usable coverage
    # backend exists at all (none -> valid=false); IMC absence alone is NOT a failure because
    # Verilator covers it.
    ok = manifest["coverage_backend"] != "none"
    result = {"valid": ok, "probe_id": manifest["probe_id"],
              "coverage_backend": manifest["coverage_backend"],
              "imc_available": manifest["imc_available"], "out": str(out),
              "manifest": manifest}
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
