#!/home/s8/Babel/.venv/bin/python
"""Dependency-free validator for .claude/references/source_registry.yaml."""
from __future__ import annotations
import argparse, json
from pathlib import Path
REQUIRED = {"id", "title", "source_type", "location", "status", "confidence", "source_quality"}

def parse_registry(text: str) -> list[dict[str, str]]:
    records = []; current = None; in_sources = False
    for raw in text.splitlines():
        line = raw.rstrip()
        if not line.strip() or line.lstrip().startswith("#"): continue
        if line.startswith("sources:"): in_sources = True; continue
        if not in_sources: continue
        stripped = line.strip()
        if stripped.startswith("- "):
            if current: records.append(current)
            current = {}; stripped = stripped[2:]
            if ":" in stripped:
                k, v = stripped.split(":", 1); current[k.strip()] = v.strip().strip('"')
        elif current is not None and ":" in stripped:
            k, v = stripped.split(":", 1); current[k.strip()] = v.strip().strip('"')
    if current: records.append(current)
    return records

def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument("--root", default="."); ap.add_argument("--registry", default=".claude/references/source_registry.yaml"); args = ap.parse_args()
    root = Path(args.root).resolve(); path = root / args.registry; failures = []
    if not path.is_file(): failures.append(f"missing-registry:{args.registry}"); records = []
    else:
        records = parse_registry(path.read_text(encoding="utf-8", errors="replace"))
        if not records: failures.append("no-source-records")
    ids = set()
    for idx, rec in enumerate(records):
        label = rec.get("id", f"record-{idx}")
        for key in sorted(REQUIRED - set(rec)): failures.append(f"missing-key:{label}:{key}")
        if label in ids: failures.append(f"duplicate-id:{label}")
        ids.add(label)
        loc = rec.get("location", "")
        if loc and not any(ch in loc for ch in ["*", "://"]) and not (root / loc).exists(): failures.append(f"missing-location:{label}:{loc}")
    result = {"valid": not failures, "records": len(records), "failures": failures}
    print(json.dumps(result, indent=2, ensure_ascii=False)); return 0 if result["valid"] else 1
if __name__ == "__main__": raise SystemExit(main())
