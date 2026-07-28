#!/home/s8/Babel/.venv/bin/python
"""Render project-level CBB collateral from manifest and optional MAS.

This script is intentionally dependency-free. It does not generate design RTL from MAS;
it renders glue collateral that points generated wrapper RTL at the project-local CBB
library, assertion bind deck, and CDC/RDC waiver template.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
from datetime import datetime, timezone
from pathlib import Path


def rel(path: Path, root: Path) -> str:
    return str(path.resolve().relative_to(root.resolve())).replace("\\", "/")


def load_json(path: Path) -> dict:
    if not path.is_file():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def mas_reuse_modules(mas: dict) -> list[dict]:
    out: list[dict] = []
    for mod in mas.get("modules", []) or []:
        if not isinstance(mod, dict):
            continue
        reuse = mod.get("reuse") or (mod.get("cbb") or {}).get("reuse")
        if reuse and str(reuse).lower() not in {"none", "false", "no"}:
            out.append(mod)
    return out


def render_reuse_manifest(root: Path, design_root: Path, manifest: dict, mas: dict, out: Path) -> None:
    modules_by_reuse = {m.get("reuse"): m for m in manifest.get("modules", []) if isinstance(m, dict)}
    mas_modules = mas_reuse_modules(mas)
    used = []
    missing = []
    for mod in mas_modules:
        reuse = mod.get("reuse") or (mod.get("cbb") or {}).get("reuse")
        record = modules_by_reuse.get(reuse)
        if record:
            used.append({
                "mas_module": mod.get("name"),
                "reuse": reuse,
                "implementation_module": record.get("module"),
                "implementation": record.get("implementation"),
                "wiki": record.get("wiki"),
                "cdc_class": record.get("cdc_class"),
                "maturity": record.get("maturity"),
                "verification": record.get("verification", []),
                "test_targets": record.get("test_targets", []),
                "limitations": record.get("limitations", []),
            })
        else:
            missing.append({"mas_module": mod.get("name"), "reuse": reuse})

    rendered = {
        "schema_version": 2,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "design_name": manifest.get("design_name"),
        "library_version": manifest.get("library_version"),
        "maturity": manifest.get("maturity"),
        "ready_for_synth": manifest.get("ready_for_synth", False),
        "mas_present": bool(mas),
        "mas_reuse_modules": len(mas_modules),
        "used_cbb": used,
        "missing_cbb_reuse": missing,
        "available_cbb": manifest.get("modules", []),
        "source_manifest": rel(design_root / "cbb" / "manifest.json", root),
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(rendered, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def render_bind_deck(root: Path, design_root: Path, manifest: dict, out: Path) -> None:
    bind_deck = root / str(manifest.get("sva_bind_deck", ""))
    include_path = os.path.relpath(bind_deck, out.parent).replace("\\", "/") if bind_deck.exists() else ""
    lines = [
        "// Auto-rendered CBB bind deck wrapper.",
        "// Include this file in verification/formal runs only.",
        f"// Source bind deck: {rel(bind_deck, root) if bind_deck.exists() else manifest.get('sva_bind_deck')}",
        "",
    ]
    if bind_deck.exists():
        lines.append(f'`include "{include_path}"')
    else:
        lines.append("// ERROR: source bind deck missing; run validate_cbb_collateral.py")
    lines.append("")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines), encoding="utf-8")


def render_cdc_waiver(
    root: Path, design_root: Path, manifest: dict, out: Path
) -> None:
    project_waiver = root / str(
        manifest.get(
            "cdc_waiver_template",
            rel(design_root / "cdc" / "cbb_project_waiver.tcl", root),
        )
    )
    out.parent.mkdir(parents=True, exist_ok=True)
    if project_waiver.exists():
        shutil.copyfile(project_waiver, out)
    else:
        out.write_text(
            "# Auto-rendered placeholder. Project CBB waiver template is missing.\n",
            encoding="utf-8",
        )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default="gpgpu_chiplets")
    ap.add_argument("--mas", default=None)
    args = ap.parse_args()

    root = Path(args.root).resolve()
    design_root = root / "designs" / args.design
    manifest_path = design_root / "cbb" / "manifest.json"
    mas_path = Path(args.mas).resolve() if args.mas else design_root / "mas" / "mas.json"

    manifest = load_json(manifest_path)
    if not manifest:
        print(json.dumps({"valid": False, "error": f"missing-manifest:{rel(manifest_path, root)}"}, indent=2))
        return 1
    mas = load_json(mas_path)

    generated_dir = design_root / "cbb" / "generated"
    reuse_out = generated_dir / "cbb_reuse_manifest.json"
    bind_out = design_root / "formal" / "cbb_bind_auto.sv"
    waiver_out = design_root / "cdc" / "cbb_cdc_waiver_auto.tcl"

    render_reuse_manifest(root, design_root, manifest, mas, reuse_out)
    render_bind_deck(root, design_root, manifest, bind_out)
    render_cdc_waiver(root, design_root, manifest, waiver_out)

    result = {
        "valid": True,
        "design": args.design,
        "library_version": manifest.get("library_version"),
        "maturity": manifest.get("maturity"),
        "ready_for_synth": manifest.get("ready_for_synth", False),
        "mas": rel(mas_path, root) if mas_path.exists() else None,
        "outputs": {
            "reuse_manifest": rel(reuse_out, root),
            "bind_deck": rel(bind_out, root),
            "cdc_waiver": rel(waiver_out, root),
        },
    }
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
