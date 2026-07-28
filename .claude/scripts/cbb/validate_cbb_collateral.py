#!/home/s8/Babel/.venv/bin/python
"""Validate project-level CBB collateral consistency and evidence linkage."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Optional


def rel(path: Path, root: Path) -> str:
    return str(path.resolve().relative_to(root.resolve())).replace("\\", "/")


def load_json(path: Path) -> dict:
    if not path.is_file():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def manifest_path(root: Path, value: object) -> Path:
    return root / str(value or "")


def filelist_files(path: Path, root: Path, failures: list[str], seen: set[Path]) -> list[Path]:
    resolved = path.resolve()
    if resolved in seen:
        return []
    seen.add(resolved)
    if not path.is_file():
        failures.append(f"missing-filelist:{rel(path, root)}")
        return []

    files: list[Path] = []
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("+incdir+"):
            continue
        if line.startswith("-f "):
            nested = root / line[3:].strip()
            files.extend(filelist_files(nested, root, failures, seen))
            continue
        if line.startswith("-") or line.startswith("+"):
            continue
        candidate = root / line
        if not candidate.is_file():
            failures.append(f"missing-filelist-entry:{line}")
        else:
            files.append(candidate)
    return files


def require_path_field(
    manifest: dict, key: str, root: Path, failures: list[str]
) -> Optional[Path]:
    value = manifest.get(key)
    if not value:
        failures.append(f"manifest-missing-key:{key}")
        return None
    path = manifest_path(root, value)
    if not path.is_file():
        failures.append(f"missing-{key}:{value}")
    return path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default="gpgpu_chiplets")
    args = ap.parse_args()

    root = Path(args.root).resolve()
    design_root = root / "designs" / args.design
    manifest_file = design_root / "cbb" / "manifest.json"
    failures: list[str] = []
    warnings: list[str] = []

    manifest = load_json(manifest_file)
    if not manifest:
        failures.append(f"missing-json:{rel(manifest_file, root)}")
        manifest = {}

    schema_version = manifest.get("schema_version", manifest.get("version"))
    if schema_version != 2:
        failures.append(f"unsupported-schema-version:{schema_version}")

    for key in [
        "library_version",
        "design_name",
        "scope",
        "maturity",
        "ready_for_synth",
        "modules",
        "quality_gates",
    ]:
        if key not in manifest:
            failures.append(f"manifest-missing-key:{key}")

    if manifest.get("design_name") not in {None, args.design}:
        failures.append(
            f"manifest-design-mismatch:{manifest.get('design_name')}:{args.design}"
        )

    rtl_filelist = require_path_field(manifest, "rtl_filelist", root, failures)
    sva_filelist = require_path_field(manifest, "sva_filelist", root, failures)
    for key in [
        "sva_bind_deck",
        "cdc_intent_template",
        "cdc_waiver_template",
        "verification_plan",
        "formal_targets",
        "test_runner",
    ]:
        require_path_field(manifest, key, root, failures)

    documentation = manifest.get("documentation") or []
    if not isinstance(documentation, list) or not documentation:
        failures.append("manifest-documentation-empty")
        documentation = []
    for value in documentation:
        path = manifest_path(root, value)
        if not path.is_file():
            failures.append(f"missing-documentation:{value}")

    rtl_files = (
        filelist_files(rtl_filelist, root, failures, set()) if rtl_filelist else []
    )
    if sva_filelist:
        filelist_files(sva_filelist, root, failures, set())
    rtl_text = "\n".join(
        path.read_text(encoding="utf-8", errors="replace") for path in rtl_files
    )
    rtl_file_set = {path.resolve() for path in rtl_files}

    seen_reuse: set[str] = set()
    seen_modules: set[str] = set()
    modules = manifest.get("modules") or []
    if not isinstance(modules, list) or not modules:
        failures.append("manifest-modules-empty")
        modules = []

    for idx, module in enumerate(modules):
        if not isinstance(module, dict):
            failures.append(f"bad-module-record:{idx}")
            continue
        reuse = str(module.get("reuse") or "")
        sv_module = str(module.get("module") or "")
        implementation = str(module.get("implementation") or "")
        wiki = str(module.get("wiki") or "")
        if not reuse:
            failures.append(f"missing-reuse:{idx}")
        elif reuse in seen_reuse:
            failures.append(f"duplicate-reuse:{reuse}")
        seen_reuse.add(reuse)

        if not sv_module:
            failures.append(f"missing-implementation-module:{reuse or idx}")
        elif sv_module in seen_modules:
            failures.append(f"duplicate-module-name:{sv_module}")
        else:
            seen_modules.add(sv_module)
            if not re.search(rf"\bmodule\s+{re.escape(sv_module)}\b", rtl_text):
                failures.append(f"rtl-module-not-found:{reuse}:{sv_module}")

        implementation_path = manifest_path(root, implementation)
        if not implementation:
            failures.append(f"missing-implementation-path:{reuse}")
        elif not implementation_path.is_file():
            failures.append(f"missing-implementation:{reuse}:{implementation}")
        else:
            implementation_text = implementation_path.read_text(
                encoding="utf-8", errors="replace"
            )
            if sv_module and not re.search(
                rf"\bmodule\s+{re.escape(sv_module)}\b", implementation_text
            ):
                failures.append(
                    f"implementation-module-not-found:{reuse}:{implementation}:{sv_module}"
                )
            if implementation_path.resolve() not in rtl_file_set:
                failures.append(f"implementation-not-in-rtl-filelist:{reuse}:{implementation}")

        if not wiki:
            failures.append(f"missing-wiki-field:{reuse}")
        elif not manifest_path(root, wiki).is_file():
            failures.append(f"missing-wiki:{reuse}:{wiki}")

        for key in ["cdc_class", "maturity", "verification", "test_targets"]:
            value = module.get(key)
            if value in (None, "", []):
                failures.append(f"module-missing-{key}:{reuse}")

    deferred = manifest.get("deferred") or []
    deferred_reuse: set[str] = set()
    for idx, item in enumerate(deferred):
        if not isinstance(item, dict) or not item.get("reuse") or not item.get("reason"):
            failures.append(f"bad-deferred-record:{idx}")
            continue
        reuse = str(item["reuse"])
        if reuse in deferred_reuse or reuse in seen_reuse:
            failures.append(f"duplicate-deferred-reuse:{reuse}")
        deferred_reuse.add(reuse)

    test_report_value = manifest.get("test_report")
    test_report = manifest_path(root, test_report_value) if test_report_value else None
    report = load_json(test_report) if test_report and test_report.is_file() else {}
    if not report:
        warnings.append(f"test-report-not-present:{test_report_value}")
    elif manifest.get("ready_for_synth") and not report.get("ready_for_synth"):
        failures.append("manifest-ready-for-synth-conflicts-with-test-report")

    result = {
        "valid": not failures,
        "design": args.design,
        "schema_version": schema_version,
        "library_version": manifest.get("library_version"),
        "maturity": manifest.get("maturity"),
        "ready_for_synth": manifest.get("ready_for_synth"),
        "modules": len(modules),
        "rtl_files": len(rtl_files),
        "documentation": len(documentation),
        "test_report_status": report.get("status") if report else None,
        "failures": failures,
        "warnings": warnings,
    }
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
