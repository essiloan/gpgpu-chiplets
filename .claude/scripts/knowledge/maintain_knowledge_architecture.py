#!/home/s8/Babel/.venv/bin/python
"""Create/check the local knowledge directory architecture for cadence_harness."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

KNOWLEDGE_DIRS = [
    "wiki/cbb/sync", "wiki/cbb/clock-reset", "wiki/cbb/fifo-buffer", "wiki/cbb/memory", "wiki/cbb/arbiters", "wiki/cbb/interconnect", "wiki/cbb/wrappers",
    "wiki/protocols/bus", "wiki/protocols/chiplet", "wiki/protocols/serial", "wiki/protocols/memory", "wiki/protocols/_pdf_summaries",
    "wiki/interfaces/streaming-handshake", "wiki/interfaces/register-map", "wiki/interfaces/interrupt", "wiki/interfaces/clock-reset-domain", "wiki/interfaces/chiplet-boundary",
    "wiki/verification/testbench-patterns", "wiki/verification/uvm", "wiki/verification/verilator-cpp", "wiki/verification/assertions-sva", "wiki/verification/coverage", "wiki/verification/formal", "wiki/verification/cdc-rdc", "wiki/verification/lint", "wiki/verification/scoreboards",
    "wiki/synthesis/sdc-patterns", "wiki/synthesis/constraints", "wiki/synthesis/retiming", "wiki/synthesis/clock-gating", "wiki/synthesis/area-timing-power-tradeoffs",
    "wiki/physical-design/floorplan", "wiki/physical-design/pin-placement", "wiki/physical-design/power-plan", "wiki/physical-design/mmmc", "wiki/physical-design/cts", "wiki/physical-design/placement-route", "wiki/physical-design/extraction", "wiki/physical-design/sta", "wiki/physical-design/ir-em-power", "wiki/physical-design/signoff-checklists",
    "wiki/pdk/asap7/cells", "wiki/pdk/asap7/corners", "wiki/pdk/asap7/lef-lib-qrc", "wiki/pdk/asap7/drc-lvs-pex", "wiki/pdk/asap7/limitations",
    "wiki/tools/cadence/xcelium", "wiki/tools/cadence/genus", "wiki/tools/cadence/innovus", "wiki/tools/cadence/jaspergold", "wiki/tools/cadence/conformal", "wiki/tools/cadence/tempus", "wiki/tools/cadence/voltus", "wiki/tools/cadence/quantus-physverify",
    "wiki/design-patterns/gpgpu", "wiki/design-patterns/chiplet", "wiki/design-patterns/noc", "wiki/design-patterns/dma", "wiki/design-patterns/cache-memory", "wiki/design-patterns/ai-accelerator",
    "wiki/codingstyle/systemverilog", "wiki/codingstyle/naming", "wiki/codingstyle/reset-clock", "wiki/codingstyle/synthesizable-rtl", "wiki/codingstyle/review-checklists",
    "wiki/glossary", "wiki/source-digests/local", "wiki/source-digests/official", "wiki/source-digests/standards", "wiki/source-digests/open-source-eda", "wiki/source-digests/academic", "wiki/source-digests/community",
    "wiki/lessons/architecture", "wiki/lessons/rtl", "wiki/lessons/verification", "wiki/lessons/synthesis", "wiki/lessons/pd",
    ".claude/scripts/knowledge", ".claude/run_artifacts/knowledge_index", ".claude/run_artifacts/knowledge_cache/pdf_text", ".claude/run_artifacts/retrieval_logs",
]
REQUIRED_FILES = [
    "wiki/README.md", "wiki/_taxonomy.md", ".claude/references/knowledge_source_policy.md", ".claude/references/knowledge_taxonomy.md", ".claude/references/source_registry.yaml", ".claude/references/synonyms.yaml",
    ".claude/schemas/knowledge_source.schema.json", ".claude/schemas/wiki_entry.schema.json", ".claude/schemas/knowledge_catalog.schema.json",
]

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    missing_dirs = []
    created_dirs = []
    for rel in KNOWLEDGE_DIRS:
        path = root / rel
        if path.is_dir():
            continue
        missing_dirs.append(rel)
        if args.apply:
            path.mkdir(parents=True, exist_ok=True)
            (path / ".gitkeep").touch(exist_ok=True)
            created_dirs.append(rel)
    missing_files = [rel for rel in REQUIRED_FILES if not (root / rel).is_file()]
    if args.apply:
        missing_dirs = []
        missing_files = [rel for rel in REQUIRED_FILES if not (root / rel).is_file()]
    result = {"valid": not missing_dirs and not missing_files, "missing_dirs": missing_dirs, "created_dirs": created_dirs, "missing_files": missing_files}
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 1 if args.check and not result["valid"] else 0

if __name__ == "__main__":
    raise SystemExit(main())
