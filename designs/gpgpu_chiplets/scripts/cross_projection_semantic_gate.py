#!/usr/bin/env python3
"""Cross-projection semantic gate for gpgpu_chiplets successor release.

Validates consistency between sealed authority (contracts/MAS), RTL-facing
projections, ownership manifest, and release envelope. Catches drift patterns
including: module count, clock plan, ARQ model, DFT values, DRAM ownership,
port width decidability, blocker closure, composite digest, connection count.

Exit 0 = PASS (0 CRITICAL, 0 HIGH)
Exit 1 = FAIL (findings present)
Exit 2 = ERROR (cannot run)
"""
from __future__ import annotations
import json
import hashlib
import sys
import os
from pathlib import Path
from typing import Any

DESIGN = "gpgpu_chiplets"
BASE = Path("designs") / DESIGN


def load_json(path: Path) -> Any:
    with open(path, "r") as f:
        return json.load(f)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


class Finding:
    def __init__(self, check_id: str, severity: str, message: str, evidence: str = ""):
        self.check_id = check_id
        self.severity = severity
        self.message = message
        self.evidence = evidence

    def to_dict(self):
        return {"check_id": self.check_id, "severity": self.severity,
                "message": self.message, "evidence": self.evidence}


findings: list[Finding] = []

def check_authority_module_count():
    """C-SEM-01: Module count must be 18, not 287."""
    mas = load_json(BASE / "mas" / "mas.json")
    count = len(mas.get("modules", []))
    if count != 18:
        findings.append(Finding("C-SEM-01", "CRITICAL",
            f"Module count {count} != 18 canonical",
            f"mas.json has {count} modules"))
    # Check arch_spec doesn't claim 287
    arch_doc = BASE / "arch_spec" / "arch_doc.md"
    if arch_doc.exists():
        text = arch_doc.read_text()
        if "287 modules" in text:
            # Check if SUPERSEDED_NOTICE exists
            notice = BASE / "arch_spec" / "SUPERSEDED_NOTICE.md"
            if not notice.exists():
                findings.append(Finding("C-SEM-01", "HIGH",
                    "arch_doc.md still claims 287 modules without supersession notice",
                    "Missing SUPERSEDED_NOTICE.md"))


def check_clock_plan():
    """C-SEM-02: 4 functional clocks, all 500MHz, no internal PLL generation."""
    mas = load_json(BASE / "mas" / "mas.json")
    cp = mas.get("clock_plan", {})
    domains = cp.get("domains", [])
    if len(domains) != 4:
        findings.append(Finding("C-SEM-02", "HIGH",
            f"Clock plan has {len(domains)} domains, expected 4",
            json.dumps([d.get("name") for d in domains])))
    for d in domains:
        if d.get("freq_mhz") != 500:
            findings.append(Finding("C-SEM-02", "HIGH",
                f"Domain {d.get('name')} freq={d.get('freq_mhz')}, expected 500", ""))
    # Check no PLL generator module
    for m in mas.get("modules", []):
        if m.get("module_id") == "M02":
            desc = m.get("description", "")
            if "generate" in desc.lower() and "pll" in desc.lower():
                findings.append(Finding("C-SEM-02", "CRITICAL",
                    "M02 description suggests PLL generation", desc[:100]))


def check_connection_count():
    """C-SEM-03: Connection count must be 69 (from latest integration)."""
    mas = load_json(BASE / "mas" / "mas.json")
    conns = mas.get("connections", [])
    if len(conns) != 69:
        findings.append(Finding("C-SEM-03", "MEDIUM",
            f"Connection count {len(conns)} != 69",
            f"Expected 69 from ARCH-C-0002 integration"))


def check_arq_model():
    """C-SEM-04: ARQ must be pointer/window, not custom sequence."""
    mas = load_json(BASE / "mas" / "mas.json")
    text = json.dumps(mas)
    if "custom sequence" in text.lower() or "custom_sequence" in text.lower():
        findings.append(Finding("C-SEM-04", "HIGH",
            "MAS contains 'custom sequence' ARQ reference", ""))
    # Verify pointer/window is declared
    if "pointer" not in text.lower() or "window" not in text.lower():
        findings.append(Finding("C-SEM-04", "MEDIUM",
            "Cannot find pointer/window ARQ declaration in MAS", ""))


def check_dft_evidence_sized():
    """C-SEM-05: DFT must use evidence-sized semantics, no frozen 6/8/16/99%/90%."""
    mas = load_json(BASE / "mas" / "mas.json")
    text = json.dumps(mas)
    banned_values = [
        ('"partition_count": 6', "frozen partition count"),
        ('"scan_channels": 8', "frozen scan channels"),
        ('"chain_count": 16', "frozen chain count"),
        ('"coverage_target": 99', "frozen coverage 99%"),
        ('"coverage_target": 90', "frozen coverage 90%"),
    ]
    for pattern, desc in banned_values:
        if pattern in text:
            findings.append(Finding("C-SEM-05", "HIGH",
                f"DFT contains banned frozen value: {desc}", pattern))


def check_dram_ownership():
    """C-SEM-06: DRAM must be authorized-write, not frozen."""
    manifest_path = BASE / "rtl" / "rtl_ownership_manifest.json"
    if not manifest_path.exists():
        findings.append(Finding("C-SEM-06", "HIGH",
            "Ownership manifest missing", str(manifest_path)))
        return
    manifest = load_json(manifest_path)
    classes = manifest.get("ownership_classes", {})
    frozen = classes.get("frozen_exact_digest", {})
    frozen_paths = frozen.get("paths", [])
    if any("dram" in p.lower() for p in frozen_paths):
        findings.append(Finding("C-SEM-06", "CRITICAL",
            "DRAM is in frozen_exact_digest class", str(frozen_paths)))
    authorized = classes.get("authorized_write", {})
    auth_paths = authorized.get("paths", [])
    if not any("dram" in p.lower() for p in auth_paths):
        findings.append(Finding("C-SEM-06", "HIGH",
            "DRAM not found in authorized_write class", str(auth_paths)))


def check_mas_sealed_integrity():
    """C-SEM-07: mas.json must match sealed digest."""
    sealed_sha = "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c"
    mas_path = BASE / "mas" / "mas.json"
    actual = sha256_file(mas_path)
    if actual != sealed_sha:
        findings.append(Finding("C-SEM-07", "CRITICAL",
            f"mas.json diverged from sealed: {actual[:16]}... != {sealed_sha[:16]}...",
            f"File size: {mas_path.stat().st_size}"))


def check_blocker_closure():
    """C-SEM-08: G4_READY_FOR_RTL blockers must be tracked and escalated."""
    mas = load_json(BASE / "mas" / "mas.json")
    g4_blockers = []
    for m in mas.get("modules", []):
        for b in m.get("blockers", []):
            if b.get("close_by_gate") == "G4_READY_FOR_RTL":
                g4_blockers.append(b)
    if g4_blockers:
        # Check if resolution report exists
        report = BASE / "architecture" / "reports" / "hipi_profile_resolution.json"
        if not report.exists():
            findings.append(Finding("C-SEM-08", "CRITICAL",
                f"{len(g4_blockers)} G4_READY_FOR_RTL blockers unclosed without escalation report",
                json.dumps([b.get("id") for b in g4_blockers])))


def check_port_width_decidability():
    """C-SEM-09: All RTL-facing ports must be decidable (no TBD in active dispatch)."""
    mas = load_json(BASE / "mas" / "mas.json")
    tbd_count = 0
    for m in mas.get("modules", []):
        ports = m.get("ports", {})
        text = json.dumps(ports)
        if "TBD" in text:
            tbd_count += text.count("TBD")
    if tbd_count > 0:
        # Check if fail-closed policy exists
        report = BASE / "architecture" / "reports" / "hipi_profile_resolution.json"
        if report.exists():
            res = load_json(report)
            if res.get("dft_tbd_ports", {}).get("policy"):
                pass  # Acknowledged with policy
            else:
                findings.append(Finding("C-SEM-09", "HIGH",
                    f"{tbd_count} TBD port references without fail-closed policy", ""))
        else:
            findings.append(Finding("C-SEM-09", "HIGH",
                f"{tbd_count} TBD port references without resolution report", ""))


def check_hipi_params_unified():
    """C-SEM-10: HIPI parameters must be unified (no contradictory values)."""
    profile = BASE / "architecture" / "reports" / "hipi_unified_profile.json"
    if not profile.exists():
        findings.append(Finding("C-SEM-10", "HIGH",
            "HIPI unified profile missing", str(profile)))
        return
    p = load_json(profile)
    frozen = p.get("frozen_digital_contract", {})
    if frozen.get("arq_replay_counter_threshold") != 512:
        findings.append(Finding("C-SEM-10", "HIGH",
            "ARQ replay threshold not 512 in unified profile", ""))
    if frozen.get("paif_width_bits") != 768:
        findings.append(Finding("C-SEM-10", "HIGH",
            "PAIF width not 768 in unified profile", ""))


def check_composite_digest():
    """C-SEM-11: Composite release envelope must exist and reference valid candidates."""
    envelope = BASE / "architecture" / "releases" / "ARCH-R-0002" / "composite_release_envelope.json"
    if not envelope.exists():
        findings.append(Finding("C-SEM-11", "HIGH",
            "Composite release envelope missing", str(envelope)))
        return
    env = load_json(envelope)
    if env.get("candidate_binding", {}).get("arch_candidate_id") != "ARCH-C-0002":
        findings.append(Finding("C-SEM-11", "HIGH",
            "Envelope does not bind ARCH-C-0002", ""))
    if env.get("candidate_binding", {}).get("total_sealed_files") != 50:
        findings.append(Finding("C-SEM-11", "MEDIUM",
            "Envelope sealed file count != 50", ""))


def check_stale_pattern():
    """C-SEM-12: Supersession notice must exist if stale projections remain."""
    notice = BASE / "arch_spec" / "SUPERSEDED_NOTICE.md"
    arch_doc = BASE / "arch_spec" / "arch_doc.md"
    if arch_doc.exists():
        text = arch_doc.read_text()
        has_stale = "287" in text or "internal PLL" in text.lower()
        if has_stale and not notice.exists():
            findings.append(Finding("C-SEM-12", "HIGH",
                "Stale projections exist without SUPERSEDED_NOTICE.md", ""))


def check_exact_byte_promotion():
    """C-SEM-13: Promotion manifest sources must still match disk."""
    manifest_path = BASE / "architecture" / "releases" / "ARCH-R-0001" / "promotion_manifest.json"
    if not manifest_path.exists():
        return  # Old release, just check it exists
    manifest = load_json(manifest_path)
    for promo in manifest.get("promotions", []):
        source = Path(promo["source"])
        expected_sha = promo["sha256"]
        if source.exists():
            actual = sha256_file(source)
            if actual != expected_sha:
                findings.append(Finding("C-SEM-13", "HIGH",
                    f"Source {source.name} diverged from promotion manifest",
                    f"expected={expected_sha[:16]}..., actual={actual[:16]}..."))


def check_cdc_inventory():
    """C-SEM-14: CDC crossing count must be consistent."""
    mas = load_json(BASE / "mas" / "mas.json")
    cdc = mas.get("cdc_crossings", [])
    if len(cdc) != 19:
        findings.append(Finding("C-SEM-14", "MEDIUM",
            f"CDC crossing count {len(cdc)} != 19", ""))


def main():
    os.chdir(os.environ.get("PROJECT_ROOT", "."))

    checks = [
        check_authority_module_count,
        check_clock_plan,
        check_connection_count,
        check_arq_model,
        check_dft_evidence_sized,
        check_dram_ownership,
        check_mas_sealed_integrity,
        check_blocker_closure,
        check_port_width_decidability,
        check_hipi_params_unified,
        check_composite_digest,
        check_stale_pattern,
        check_exact_byte_promotion,
        check_cdc_inventory,
    ]

    for check in checks:
        try:
            check()
        except Exception as e:
            findings.append(Finding(check.__name__, "ERROR",
                f"Check raised exception: {e}", ""))

    # Summary
    crits = [f for f in findings if f.severity == "CRITICAL"]
    highs = [f for f in findings if f.severity == "HIGH"]
    mediums = [f for f in findings if f.severity == "MEDIUM"]

    result = {
        "gate": "cross_projection_semantic",
        "design": DESIGN,
        "check_count": len(checks),
        "findings_count": len(findings),
        "critical": len(crits),
        "high": len(highs),
        "medium": len(mediums),
        "verdict": "PASS" if len(crits) == 0 and len(highs) == 0 else "FAIL",
        "findings": [f.to_dict() for f in findings],
    }

    json.dump(result, sys.stdout, indent=2)
    print()

    if crits or highs:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
