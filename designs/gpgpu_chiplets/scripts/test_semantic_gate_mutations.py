#!/usr/bin/env python3
"""Negative mutation test suite for cross_projection_semantic_gate.py.

Each test injects a specific mutation and verifies the gate CATCHES it.
A gate that passes with a mutation present is a false-negative (test failure).
"""
from __future__ import annotations
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

DESIGN_BASE = Path("designs/gpgpu_chiplets")
GATE_SCRIPT = DESIGN_BASE / "scripts" / "cross_projection_semantic_gate.py"
PYTHON = os.environ.get("BB_CAD_PYTHON", sys.executable)


class MutationTest:
    def __init__(self, name: str, setup_fn, teardown_fn, expected_check_id: str):
        self.name = name
        self.setup_fn = setup_fn
        self.teardown_fn = teardown_fn
        self.expected_check_id = expected_check_id


def run_gate() -> dict:
    """Run the gate and return parsed output."""
    result = subprocess.run(
        [PYTHON, str(GATE_SCRIPT)],
        capture_output=True, text=True,
        env={**os.environ, "PROJECT_ROOT": "."}
    )
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError:
        return {"verdict": "ERROR", "findings": [], "error": result.stderr}


def check_catches(output: dict, check_id: str) -> bool:
    """Verify the gate caught the mutation (finding with matching check_id)."""
    for f in output.get("findings", []):
        if f.get("check_id", "").startswith(check_id) or check_id in f.get("check_id", ""):
            if f.get("severity") in ("CRITICAL", "HIGH"):
                return True
    return False


# --- Mutation definitions ---

def mutate_mas_append_junk():
    """Append bytes to mas.json to break sealed digest."""
    path = DESIGN_BASE / "mas" / "mas.json"
    with open(path, "a") as f:
        f.write("\n")
    return path

def restore_mas_from_source():
    """Restore mas.json from generated source."""
    src = DESIGN_BASE / "architecture" / "generated" / "mas" / "mas_candidate.json"
    dst = DESIGN_BASE / "mas" / "mas.json"
    if src.exists():
        shutil.copy2(src, dst)


def mutate_remove_superseded_notice():
    """Remove SUPERSEDED_NOTICE.md to trigger stale-pattern check."""
    path = DESIGN_BASE / "arch_spec" / "SUPERSEDED_NOTICE.md"
    backup = path.with_suffix(".md.bak")
    if path.exists():
        path.rename(backup)
    return backup

def restore_superseded_notice():
    path = DESIGN_BASE / "arch_spec" / "SUPERSEDED_NOTICE.md"
    backup = path.with_suffix(".md.bak")
    if backup.exists():
        backup.rename(path)


def mutate_remove_ownership_manifest():
    """Remove ownership manifest to trigger DRAM check."""
    path = DESIGN_BASE / "rtl" / "rtl_ownership_manifest.json"
    backup = path.with_suffix(".json.bak")
    if path.exists():
        path.rename(backup)
    return backup

def restore_ownership_manifest():
    path = DESIGN_BASE / "rtl" / "rtl_ownership_manifest.json"
    backup = path.with_suffix(".json.bak")
    if backup.exists():
        backup.rename(path)


def mutate_remove_hipi_profile():
    """Remove HIPI profile to trigger unified check."""
    path = DESIGN_BASE / "architecture" / "reports" / "hipi_unified_profile.json"
    backup = path.with_suffix(".json.bak")
    if path.exists():
        path.rename(backup)
    return backup

def restore_hipi_profile():
    path = DESIGN_BASE / "architecture" / "reports" / "hipi_unified_profile.json"
    backup = path.with_suffix(".json.bak")
    if backup.exists():
        backup.rename(path)


def mutate_remove_envelope():
    """Remove composite envelope."""
    path = DESIGN_BASE / "architecture" / "releases" / "ARCH-R-0002" / "composite_release_envelope.json"
    backup = path.with_suffix(".json.bak")
    if path.exists():
        path.rename(backup)
    return backup

def restore_envelope():
    path = DESIGN_BASE / "architecture" / "releases" / "ARCH-R-0002" / "composite_release_envelope.json"
    backup = path.with_suffix(".json.bak")
    if backup.exists():
        backup.rename(path)


def mutate_remove_resolution_report():
    """Remove HIPI resolution report."""
    path = DESIGN_BASE / "architecture" / "reports" / "hipi_profile_resolution.json"
    backup = path.with_suffix(".json.bak")
    if path.exists():
        path.rename(backup)
    return backup

def restore_resolution_report():
    path = DESIGN_BASE / "architecture" / "reports" / "hipi_profile_resolution.json"
    backup = path.with_suffix(".json.bak")
    if backup.exists():
        backup.rename(path)


MUTATIONS = [
    MutationTest("mas_digest_tampered", mutate_mas_append_junk, restore_mas_from_source, "C-SEM-07"),
    MutationTest("stale_without_notice", mutate_remove_superseded_notice, restore_superseded_notice, "C-SEM-12"),
    MutationTest("missing_ownership_manifest", mutate_remove_ownership_manifest, restore_ownership_manifest, "C-SEM-06"),
    MutationTest("missing_hipi_profile", mutate_remove_hipi_profile, restore_hipi_profile, "C-SEM-10"),
    MutationTest("missing_envelope", mutate_remove_envelope, restore_envelope, "C-SEM-11"),
    MutationTest("missing_resolution_report", mutate_remove_resolution_report, restore_resolution_report, "C-SEM-08"),
]


def main():
    os.chdir(os.environ.get("PROJECT_ROOT", "."))

    passed = 0
    failed = 0
    errors = []

    for mut in MUTATIONS:
        print(f"  MUTATION: {mut.name} ...", end=" ", flush=True)
        try:
            mut.setup_fn()
            output = run_gate()
            if check_catches(output, mut.expected_check_id):
                print("CAUGHT (good)")
                passed += 1
            else:
                print(f"MISSED (BAD) — gate returned verdict={output.get('verdict')}")
                failed += 1
                errors.append(f"{mut.name}: expected {mut.expected_check_id} not found in {[f.get('check_id') for f in output.get('findings',[])]}")
        except Exception as e:
            print(f"ERROR: {e}")
            failed += 1
            errors.append(f"{mut.name}: exception {e}")
        finally:
            try:
                mut.teardown_fn()
            except Exception:
                pass

    print(f"\n{'='*60}")
    print(f"Mutation test results: {passed} caught, {failed} missed")
    if errors:
        print("Failures:")
        for e in errors:
            print(f"  - {e}")

    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
