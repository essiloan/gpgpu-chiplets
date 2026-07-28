#!/home/s8/Babel/.venv/bin/python
"""Build the adversarial specification-review prompt for bb-spec-review.

ARCH-H0 (baseline KC-08, plan §26.3 item 5): the reviewer input must never be
silently truncated and must report honest coverage. The previous version glob'd
markdown only and cut every file to its first 3000 bytes, silently dropping
YAML/JSON/CSV and the tail of every long spec — a §26.5 stop-the-line condition
("reviewer input has undeclared truncation or unread files").

This version:
  * discovers the FULL spec set (PRD.md + arch_spec/**{.md,.csv} + mas/**{.md,.json}),
  * includes each file in full by default (no truncation),
  * only truncates when --max-bytes-per-file is explicitly given, and records
    every truncation in input_coverage.files_truncated[] with byte counts,
  * emits input_coverage with complete = (all discovered files included AND
    nothing truncated) so a downstream gate can refuse a green light built on
    partial input.

Python 3.9-safe: `from __future__ import annotations`, no runtime X|Y unions.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

# File types that carry reviewable specification content per layer.
ARCH_GLOBS = ("*.md", "*.csv")
MAS_GLOBS = ("*.md", "*.json")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _discover(prd: Path, arch_dir: Path, mas_dir: Path) -> List[Tuple[str, Path]]:
    """Return an ordered, de-duplicated (layer, path) list of the full spec set."""
    found: List[Tuple[str, Path]] = []
    seen = set()

    def add(layer: str, p: Path) -> None:
        rp = p.resolve()
        if rp in seen or not p.is_file():
            return
        seen.add(rp)
        found.append((layer, p))

    if prd.is_file():
        add("prd", prd)
    if arch_dir.is_dir():
        for pat in ARCH_GLOBS:
            for p in sorted(arch_dir.rglob(pat)):
                add("arch", p)
    if mas_dir.is_dir():
        for pat in MAS_GLOBS:
            for p in sorted(mas_dir.rglob(pat)):
                add("mas", p)
    return found


def build(
    prd_path: str,
    arch_spec_dir: str,
    mas_dir: str,
    role: str = "ruthless",
    focus: str = "feasibility,consistency,coverage",
    max_bytes_per_file: Optional[int] = None,
) -> dict:
    prd = Path(prd_path)
    arch_dir = Path(arch_spec_dir)
    mas = Path(mas_dir)

    discovered = _discover(prd, arch_dir, mas)

    specs: Dict[str, dict] = {}
    truncated: List[dict] = []
    missing_required: List[str] = []
    total_bytes = 0

    if not prd.is_file():
        missing_required.append(str(prd))
    if not arch_dir.is_dir():
        missing_required.append(str(arch_dir) + "/")
    if not mas.is_dir():
        missing_required.append(str(mas) + "/")

    for layer, p in discovered:
        raw = p.read_bytes()
        original_bytes = len(raw)
        total_bytes += original_bytes
        text = raw.decode("utf-8", errors="replace")
        included_bytes = original_bytes
        is_trunc = False
        if max_bytes_per_file is not None and original_bytes > max_bytes_per_file:
            text = text[:max_bytes_per_file] + "\n\n[... ⚠️ TRUNCATED ...]\n"
            included_bytes = max_bytes_per_file
            is_trunc = True
            truncated.append(
                {
                    "path": str(p),
                    "original_bytes": original_bytes,
                    "included_bytes": included_bytes,
                }
            )
        specs[str(p)] = {
            "layer": layer,
            "sha256": _sha256(raw),
            "original_bytes": original_bytes,
            "included_bytes": included_bytes,
            "truncated": is_trunc,
            "content": text,
        }

    files_discovered = len(discovered)
    files_included = len(specs)
    complete = (
        files_included == files_discovered
        and len(truncated) == 0
        and not missing_required
    )

    input_coverage = {
        "files_discovered": files_discovered,
        "files_included": files_included,
        "files_truncated": truncated,
        "missing_required": missing_required,
        "total_bytes": total_bytes,
        "complete": complete,
    }

    header_warn = ""
    if not complete:
        header_warn = (
            "⚠️ INPUT COVERAGE INCOMPLETE — this review MUST NOT be treated as a "
            "green light. "
            + (f"missing_required={missing_required}; " if missing_required else "")
            + (f"truncated={[t['path'] for t in truncated]}; " if truncated else "")
        )

    return {
        "role": role,
        "focus": [f.strip() for f in focus.split(",") if f.strip()],
        "instruction": (
            "Perform an adversarial cross-document specification review of PRD ↔ "
            "arch_spec ↔ MAS. Find contradictions, ambiguities, missing "
            "requirements, unimplementable constraints, and coverage gaps. Tag "
            "every finding with a severity label: [CRITICAL] / [HIGH] / [MEDIUM] "
            "/ [LOW]. Group findings under ## Consistency, ## Feasibility, and "
            "## Coverage sections."
        ),
        "coverage_warning": header_warn,
        "input_coverage": input_coverage,
        "specs": specs,
        "review_focus": ["completeness", "consistency", "ambiguity", "testability", "traceability"],
    }


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Build bb-spec-review prompt (no silent truncation).")
    ap.add_argument("--prd", required=True, help="Path to designs/<name>/PRD.md")
    ap.add_argument("--arch-spec-dir", required=True, help="Path to designs/<name>/arch_spec/")
    ap.add_argument("--mas-dir", required=True, help="Path to designs/<name>/mas/")
    ap.add_argument("--role", default="ruthless")
    ap.add_argument("--focus", default="feasibility,consistency,coverage")
    ap.add_argument(
        "--max-bytes-per-file",
        type=int,
        default=None,
        help="Optional per-file byte cap. Omit for NO truncation (default). Any "
        "truncation is recorded in input_coverage.files_truncated[].",
    )
    ap.add_argument("--coverage-out", default=None, help="Optional path to also write input_coverage JSON.")
    args = ap.parse_args(argv)

    result = build(
        args.prd,
        args.arch_spec_dir,
        args.mas_dir,
        role=args.role,
        focus=args.focus,
        max_bytes_per_file=args.max_bytes_per_file,
    )
    if args.coverage_out:
        Path(args.coverage_out).write_text(json.dumps(result["input_coverage"], indent=2))
    print(json.dumps(result, indent=2, ensure_ascii=False))
    # Exit non-zero when required inputs are missing so a caller/gate fails closed.
    return 0 if not result["input_coverage"]["missing_required"] else 2


if __name__ == "__main__":
    sys.exit(main())
