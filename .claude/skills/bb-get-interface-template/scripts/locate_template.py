#!/home/s8/Babel/.venv/bin/python
"""Locate an interface template (CBB / protocol / interface contract) by name.

Searched wiki categories (all carry `## Interface` / `## Ports` templates):
  wiki/protocols/  — bus/chiplet/memory/serial protocol contracts
  wiki/cbb/        — reusable Common Building Block contracts (sync, fifo, arbiter, …)
  wiki/interfaces/ — streaming/register/interrupt interface contracts

bb-search-cbb returns CBB paths (wiki/cbb/...) and bb-search-protocol returns
protocol paths (wiki/protocols/...); this resolver must cover BOTH so the architect
can extract a port table from either hit (Step 9 → Step 10).
"""
import json, sys
from pathlib import Path

SEARCH_DIRS = ("wiki/protocols", "wiki/cbb", "wiki/interfaces")


def locate(protocol: str, project_dir: str) -> dict:
    root = Path(project_dir)
    needle = protocol.lower().strip()
    exact, partial = [], []
    any_dir = False
    for sub in SEARCH_DIRS:
        d = root / sub
        if not d.exists():
            continue
        any_dir = True
        for f in d.rglob("*.md"):
            if f.name == "_catalog.md":
                continue
            stem = f.stem.lower()
            if needle == stem:
                exact.append(f)
            elif needle in stem:
                partial.append(f)
    candidates = exact + partial
    if not candidates:
        if not any_dir:
            return {"found": False, "error": f"wiki template dirs not found under {root}"}
        return {"found": False, "error": f"No template found for protocol: {protocol}"}
    f = candidates[0]
    try:
        rel = f.relative_to(root)
        path = str(rel)
    except ValueError:
        path = str(f)
    return {"found": True, "path": path, "protocol": f.stem,
            "match": "exact-stem" if f in exact else "substring"}


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <protocol> <project_dir>", file=sys.stderr)
        sys.exit(1)
    print(json.dumps(locate(sys.argv[1], sys.argv[2]), indent=2))
