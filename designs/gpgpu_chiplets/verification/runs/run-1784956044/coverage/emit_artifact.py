#!/home/s8/Babel/.venv/bin/python
"""Tiny emitter — writes a JSON object to a path. Used by bba-verif-coverage worker
to persist artifacts NOT produced by a dedicated spine script (coverage_holes.json,
coverage_closure_proposal.json, coverage_evidence.json, verif_coverage_report.json).
The ledger + closure are produced by coverage_ledger.py / requirement_closure.py
(spine scripts); this emitter is only for the worker's own report-shaped artifacts.
Read-only evaluator: this writes ONLY coverage-stage outputs under the bound run_tag."""
from __future__ import annotations
import argparse, json, sys
from pathlib import Path

def main() -> int:
    ap = argparse.ArgumentParser(description="Emit a coverage-stage JSON artifact (verif worker helper).")
    ap.add_argument("--from-json", required=True, help="input JSON file (the artifact body)")
    ap.add_argument("--out", required=True, help="output path")
    args = ap.parse_args()
    body = json.loads(Path(args.from_json).read_text())
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(body, indent=2))
    print(f"wrote {out} ({out.stat().st_size} bytes)")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
