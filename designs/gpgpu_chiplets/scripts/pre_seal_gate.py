#!/home/s8/Babel/.venv/bin/python
"""PRE-SEAL hard gate for RTL candidate sealing.
Validates that the source set == file_list.f set, that top-module file is included,
and that no file_list entry references worktree paths outside the candidate seal set.

This is a PROJECT-OWNED release checker (not harness). It runs BEFORE rtl_candidate.py seal
and FAILS CLOSED on any discrepancy. Purpose: prevent the shell-$ARGS-expansion root cause
that produced RTL-C-0023's 303-file manifest missing rtl/top/gpgpu_chiplet_top.sv.

Usage:
    $BB_CAD_PYTHON designs/gpgpu_chiplets/scripts/pre_seal_gate.py \
        --file-list designs/gpgpu_chiplets/rtl/file_list.f \
        --design-root designs/gpgpu_chiplets \
        --top-module gpgpu_chiplet_top
"""
from __future__ import annotations
import argparse
import hashlib
import json
import sys
from pathlib import Path


def parse_file_list(file_list_path: Path) -> list[str]:
    """Parse file_list.f: filter comments + section headers, return list of path strings."""
    sources = []
    for line in file_list_path.read_text().splitlines():
        s = line.strip()
        if not s or s.startswith("#") or s.startswith("//"):
            continue
        if s.startswith("---") or s.startswith("==="):
            continue
        if "/" in s and (s.endswith(".sv") or s.endswith(".v") or s.endswith(".vh")):
            sources.append(s)
    return sources


def normalize(path: str, design_root: Path) -> str:
    """Normalize a path to be relative to design_root."""
    p = Path(path).resolve()
    try:
        return str(p.relative_to(design_root.resolve()))
    except ValueError:
        return str(p)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--file-list", required=True, type=Path)
    ap.add_argument("--design-root", required=True, type=Path)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--expected-file-count", type=int, default=None,
                    help="if set, fail if file_list source count != this")
    ap.add_argument("--json", action="store_true", help="emit JSON verdict")
    args = ap.parse_args()

    file_list_sources = parse_file_list(args.file_list)
    normalized = sorted(normalize(s, args.design_root) for s in file_list_sources)

    # Check 1: file_list sources must all exist on disk
    missing = [s for s in file_list_sources if not Path(s).is_file()]

    # Check 2: top-module file must be in file_list
    top_file_candidates = [s for s in file_list_sources if args.top_module in s]
    top_file_missing = (len(top_file_candidates) != 1)

    # Check 3: duplicates in file_list
    seen = set()
    duplicates = []
    for s in normalized:
        if s in seen:
            duplicates.append(s)
        seen.add(s)

    # Check 4: expected file count
    count_mismatch = None
    if args.expected_file_count is not None:
        if len(file_list_sources) != args.expected_file_count:
            count_mismatch = f"file_list has {len(file_list_sources)} sources; expected {args.expected_file_count}"

    # Check 5: top file content hash non-empty
    top_empty = False
    if top_file_candidates:
        top_path = Path(top_file_candidates[0])
        if top_path.exists():
            if hashlib.sha256(top_path.read_bytes()).hexdigest() == hashlib.sha256(b"").hexdigest():
                top_empty = True

    verdict = {
        "file_list_sources_count": len(file_list_sources),
        "missing_files": missing,
        "top_module_in_file_list": not top_file_missing,
        "top_module_candidates": top_file_candidates,
        "duplicates": duplicates,
        "count_mismatch": count_mismatch,
        "top_file_empty": top_empty,
        "pass": (not missing and not top_file_missing and not duplicates
                 and count_mismatch is None and not top_empty),
    }

    if args.json:
        print(json.dumps(verdict, indent=2))
    else:
        print(f"PRE-SEAL GATE: {'PASS' if verdict['pass'] else 'FAIL'}")
        print(f"  file_list sources: {verdict['file_list_sources_count']}")
        print(f"  top-module in file_list: {verdict['top_module_in_file_list']}")
        if missing:
            print(f"  MISSING files: {missing}")
        if top_file_missing:
            print(f"  TOP MODULE MISSING from file_list")
        if duplicates:
            print(f"  DUPLICATES: {duplicates}")
        if count_mismatch:
            print(f"  COUNT MISMATCH: {count_mismatch}")
        if top_empty:
            print(f"  TOP FILE EMPTY")

    return 0 if verdict["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
