#!/home/s8/Babel/.venv/bin/python
"""Prepare the bb-spec-review input set (discovery + honest coverage).

ARCH-H0: file discovery is delegated to build_prompt so there is a SINGLE
source of truth. The previous version glob'd markdown only (rglob("*.md")),
under-counting the spec set exactly like the truncation bug (baseline KC-08).

Out of H0 scope (baseline KC-09 → ARCH-H5): actually invoking the reviewer and
producing the review report. This step still only assembles + records the input
set with its coverage, so a downstream (or the agent) can run the review with
full, declared inputs. It fails closed when a required layer is missing.

Python 3.9-safe.
"""
from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import List, Optional

from build_prompt import build


def run(
    prd_path: str,
    arch_spec_dir: str,
    mas_dir: str,
    output_dir: str,
    role: str = "ruthless",
    focus: str = "feasibility,consistency,coverage",
) -> dict:
    output = Path(output_dir)
    output.mkdir(parents=True, exist_ok=True)

    prompt = build(prd_path, arch_spec_dir, mas_dir, role=role, focus=focus)
    cov = prompt["input_coverage"]

    if cov["missing_required"]:
        result = {
            "status": "error",
            "message": "missing required spec layer(s): " + ", ".join(cov["missing_required"]),
            "input_coverage": cov,
            "role": role,
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }
        (output / "review_input.json").write_text(json.dumps(result, indent=2, ensure_ascii=False))
        return result

    result = {
        "status": "ready_for_review",
        "prd_path": prd_path,
        "arch_spec_dir": arch_spec_dir,
        "mas_dir": mas_dir,
        "file_count": cov["files_included"],
        "files": sorted(prompt["specs"].keys()),
        "input_coverage": cov,
        "role": role,
        "focus": prompt["focus"],
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
    (output / "review_input.json").write_text(json.dumps(result, indent=2, ensure_ascii=False))
    (output / "input_coverage.json").write_text(json.dumps(cov, indent=2))
    return result


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Prepare bb-spec-review input set with honest coverage.")
    ap.add_argument("--prd", required=True)
    ap.add_argument("--arch-spec-dir", required=True)
    ap.add_argument("--mas-dir", required=True)
    ap.add_argument("--output-dir", required=True)
    ap.add_argument("--role", default="ruthless")
    ap.add_argument("--focus", default="feasibility,consistency,coverage")
    args = ap.parse_args(argv)

    result = run(
        args.prd,
        args.arch_spec_dir,
        args.mas_dir,
        args.output_dir,
        role=args.role,
        focus=args.focus,
    )
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["status"] == "ready_for_review" else 2


if __name__ == "__main__":
    sys.exit(main())
