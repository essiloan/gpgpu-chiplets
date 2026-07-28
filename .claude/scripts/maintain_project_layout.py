#!/home/s8/Babel/.venv/bin/python
"""Create or validate the project-side Cadence full-flow directory contract.

This script maintains /home/s8/Babel project data-plane directories. It never
removes, renames, or rewrites user design artifacts. With --apply it only creates
missing directories and .gitkeep markers.
"""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

STANDARD_DESIGN_DIRS = [
    "idea",
    "arch_spec",
    "mas/fsm",
    "mas/datapath",
    "rtl",
    "constraints",
    "verif",
    "tb",
    "sim_results",
    "coverage",
    "formal",
    "cdc",
    "synth",
    "lec",
    "pd",
    "pd/checkpoints",
    "pd/candidates",
    "sta",
    "power",
    "physverify",
    "gdsii",
    "gdsii/candidates",
    "gdsii/releases",
    "reports",
    "runs",
    ".handoff",
    ".stale",
]
RUN_DIRS = ["scripts", "log", "report", "data", "work"]
ROOT_REQUIRED_PATHS = [
    "designs",
    "platforms",
    "platforms/asap7",
    "platforms/asap7/platform_manifest.json",
    "platforms/asap7/mmmc/corners.yaml",
    "platforms/asap7/mmmc/views.tcl",
    "designs/README.md",
    "designs/.template/cadence_full_flow_design",
]
STABLE_REPORTS = [
    "rtl_artifact.json",
    "test_report.json",
    "synth_report.json",
    "pd_report.json",
]


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def is_design_dir(path: Path) -> bool:
    if not path.is_dir():
        return False
    name = path.name
    if name.startswith(".") or name.startswith("_"):
        return False
    return True


def marker(path: Path):
    path.mkdir(parents=True, exist_ok=True)
    keep = path / ".gitkeep"
    if not keep.exists():
        keep.touch()


def write_if_missing(path: Path, text: str):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)


def apply_roots(root: Path):
    (root / "designs").mkdir(parents=True, exist_ok=True)
    (root / "platforms/asap7/mmmc").mkdir(parents=True, exist_ok=True)
    (root / "designs/.template/cadence_full_flow_design").mkdir(parents=True, exist_ok=True)
    write_if_missing(root / "designs/README.md", "# Cadence Full-Flow Design Directory Contract\n")


def apply_design(design: Path):
    for rel in STANDARD_DESIGN_DIRS:
        marker(design / rel)
    runs = design / "runs"
    if not any(p for p in runs.iterdir() if p.name != ".gitkeep"):
        for rel in RUN_DIRS:
            marker(runs / "RUN_TAG_STAGE" / rel)
        manifest = runs / "RUN_TAG_STAGE" / "manifest.json"
        if not manifest.exists():
            manifest.write_text(json.dumps({
                "schemaVersion": "1.0",
                "design": design.name,
                "stage": "<stage>",
                "runTag": "RUN_TAG_STAGE",
                "status": "planned",
                "tool": {"name": "<cadence-tool>", "version": "<version>", "binary": "<path>"},
                "platform": "asap7",
                "pdkManifest": "platforms/asap7/platform_manifest.json",
                "inputs": [],
                "outputs": [],
                "command": "<sanitized command; no license endpoints>",
                "startedAt": None,
                "endedAt": None,
                "exitCode": None,
                "notes": [],
            }, indent=2) + "\n")


def apply_template(root: Path):
    template = root / "designs/.template/cadence_full_flow_design"
    apply_design(template)
    readme = template / "README.md"
    if not readme.exists():
        readme.write_text(
            "# Cadence Full-Flow Design Template\n\n"
            "Copy this structure under designs/<design>/ for a new design.\n"
        )


def collect_designs(root: Path, selected):
    designs_root = root / "designs"
    if selected:
        return [designs_root / name for name in selected]
    if not designs_root.exists():
        return []
    return sorted(p for p in designs_root.iterdir() if is_design_dir(p))


def check(root: Path, selected=None, apply=False):
    root = root.resolve()
    if apply:
        apply_roots(root)
        apply_template(root)
    missing = []
    created = []
    warnings = []

    for rel in ROOT_REQUIRED_PATHS:
        p = root / rel
        if not p.exists():
            missing.append(rel)

    designs = collect_designs(root, selected)
    if selected:
        for d in designs:
            if apply and not d.exists():
                d.mkdir(parents=True)
                created.append(str(d.relative_to(root)))
            if not d.exists():
                missing.append(str(d.relative_to(root)))

    for design in designs:
        before = set()
        if apply:
            before = {str(p.relative_to(root)) for p in design.rglob("*")}
            apply_design(design)
        for rel in STANDARD_DESIGN_DIRS:
            if not (design / rel).is_dir():
                missing.append(str((design / rel).relative_to(root)))
        if apply:
            after = {str(p.relative_to(root)) for p in design.rglob("*")}
            created.extend(sorted(after - before))
        for stable in STABLE_REPORTS:
            p = design / stable
            if not p.exists():
                warnings.append("stable-report-not-yet-produced:%s" % p.relative_to(root))

    # Check platform manifest can be parsed without asserting every field here.
    manifest = root / "platforms/asap7/platform_manifest.json"
    if manifest.exists():
        try:
            json.loads(manifest.read_text())
        except json.JSONDecodeError as exc:
            missing.append("invalid-json:platforms/asap7/platform_manifest.json:%s" % exc)

    result = {
        "valid": not missing,
        "root": str(root),
        "checkedAt": utc_now(),
        "designs": [d.name for d in designs],
        "requiredDesignDirs": STANDARD_DESIGN_DIRS,
        "requiredRunDirs": RUN_DIRS,
        "missing": sorted(set(missing)),
        "created": sorted(set(created)),
        "warnings": sorted(set(warnings)),
    }
    return result


def main():
    ap = argparse.ArgumentParser(description="Maintain Cadence full-flow project-side directory layout")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", action="append", help="limit to one design name; may be repeated")
    ap.add_argument("--apply", action="store_true", help="create missing directories and .gitkeep markers; never deletes")
    ap.add_argument("--check", action="store_true", help="validate layout; default when --apply is not supplied")
    args = ap.parse_args()
    result = check(Path(args.root), selected=args.design, apply=args.apply)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
