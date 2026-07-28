#!/home/s8/Babel/.venv/bin/python
"""run_review.py — assemble the code-review prompt (NO external LLM call).

ADVISORY. There is NO standalone `claude --print` runner in this harness: the
review itself is the CALLING agent's own LLM turn. This script only ASSEMBLES
the full prompt text (role + RTL contents + MAS + output-format + schema hint)
and prints it, so the agent can render its review, then feed that review markdown
to parse_review.py.

Read-only: reads RTL/MAS via build_prompt.build(); writes nothing unless -o given
(prompt text only).
"""
from __future__ import annotations
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_prompt import build  # noqa: E402

SCHEMA_HINT = (
    "After reviewing, output findings ONLY in the block format described above. "
    "They will be parsed against rtl_review_report.schema.json findings[] "
    "(finding_id/severity/category/file/line/evidence/rationale/suggested_action/"
    "blocking/status). Review is ADVISORY (BB_RTL_REVIEW_MODE=advisory): default "
    "blocking=false; append ' [BLOCKING]' to a severity tag only for a true "
    "release-gating defect."
)


def assemble(rtl_dir: str, mas_path: str, role: str, file_list: str | None) -> str:
    ctx = build(rtl_dir, mas_path, role, file_list=file_list)
    parts = []
    parts.append(f"# RTL Code Review ({role}, ADVISORY)\n")
    parts.append(ctx["role_instruction"] + "\n")
    parts.append("## Review dimensions\n" + ", ".join(ctx["review_dimensions"]) + "\n")
    parts.append("## Output format\n" + ctx["output_format_instruction"] + "\n")
    parts.append("## MAS\n")
    if ctx["mas_summarized"]:
        parts.append("(MAS section outline — full text exceeded cap)\n")
    parts.append(ctx["mas_content"] + "\n")
    parts.append("## RTL sources\n")
    for entry in ctx["rtl_contents"]:
        parts.append(f"\n### FILE: {entry['file']}"
                     + (" (truncated)" if entry.get("truncated") else "")
                     + (" (omitted: total cap)" if entry.get("omitted") else "") + "\n")
        if entry["content"]:
            parts.append("```systemverilog\n" + entry["content"] + "\n```\n")
    parts.append("\n" + SCHEMA_HINT + "\n")
    return "\n".join(parts)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl_dir", required=True)
    ap.add_argument("--mas_path", required=True)
    ap.add_argument("--role", default="ruthless")
    ap.add_argument("--file_list", default=None)
    ap.add_argument("-o", "--out", default=None)
    args = ap.parse_args()
    prompt = assemble(args.rtl_dir, args.mas_path, args.role, args.file_list)
    if args.out:
        Path(args.out).write_text(prompt)
    print(prompt)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
