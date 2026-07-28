#!/home/s8/Babel/.venv/bin/python
"""verify_mas_outputs.py — verify MAS outputs[] sha256 freshness, self-entry aware.

The MAS `outputs[]` list carries a sha256 per output file for downstream freshness
checks (bba-guru-rtl refuses to proceed on drift). One of those entries is a
**self-entry** (`path == "mas.json"`) whose stored hash uses the Nix-style blank-field
convention (blank the field to 64 zeros, re-serialize, hash) — it is NOT
`sha256(mas.json on disk)`. A naive per-file sha256 therefore always "mismatches" the
self-entry and produces a spurious arch-needs-fix.

This verifier:
  - SKIPs the self-entry (self-referential — not raw-hashable; regenerating mas.json
    refreshes it). A drift on the self-entry alone is not reported.
  - RAW-sha256 every other outputs[] file and reports drift (stored vs disk).

Exit 0 = no drift; 1 = drift / missing file. Used by bba-guru-rtl's MAS drift check.

CLI:
    $BB_CAD_PYTHON verify_mas_outputs.py --mas-path <mas.json> [--out <report.json>]
"""
from __future__ import annotations
import argparse
import hashlib
import json
import sys
from pathlib import Path


def _sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def verify_mas_outputs(mas_path: str) -> dict:
    mas_p = Path(mas_path)
    base = mas_p.parent  # outputs[] paths are relative to the mas.json directory
    mas = json.loads(mas_p.read_text())

    checked = 0
    skipped_self = 0
    drift = []  # {path, stored, disk}
    missing = []

    for o in mas.get("outputs", []) or []:
        if not isinstance(o, dict):
            continue
        rel = o.get("path", "")
        # Self-entry: mas.json references itself with the Nix blank-field hash — not
        # raw-hashable. Skip it (regen refreshes it; a standalone drift here is meaningless).
        if Path(rel).name == "mas.json":
            skipped_self += 1
            continue
        p = base / rel
        if not p.is_file():
            missing.append({"path": rel, "stored": o.get("sha256")})
            continue
        checked += 1
        disk = _sha256_file(p)
        if disk != o.get("sha256"):
            drift.append({"path": rel, "stored": o.get("sha256"), "disk": disk})

    ok = not drift and not missing
    return {
        "mas_path": str(mas_p),
        "checked": checked,
        "skipped_self_entry": skipped_self,
        "drift": drift,
        "missing": missing,
        "ok": ok,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Verify MAS outputs[] sha256 (self-entry aware).")
    ap.add_argument("--mas-path", required=True, help="path to mas.json")
    ap.add_argument("--out", default=None, help="optional JSON report path")
    args = ap.parse_args()

    report = verify_mas_outputs(args.mas_path)
    if args.out:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, indent=2))

    print(json.dumps(report, indent=2))
    if not report["ok"]:
        for d in report["drift"]:
            print(f"DRIFT: {d['path']} (stored {d['stored'][:12]}… ≠ disk {d['disk'][:12]}…)",
                  file=sys.stderr)
        for m in report["missing"]:
            print(f"MISSING: {m['path']}", file=sys.stderr)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
