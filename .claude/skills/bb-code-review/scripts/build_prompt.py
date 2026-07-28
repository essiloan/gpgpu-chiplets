#!/home/s8/Babel/.venv/bin/python
"""Build code review prompt from RTL sources and specifications.

ADVISORY review (BB_RTL_REVIEW_MODE=advisory default). This assembles the prompt
+ the schema/output-format instruction. There is NO external `claude --print`
runner: the review is produced by the CALLING agent's own LLM turn over this
prompt. parse_review.py then turns that markdown into structured findings.

Fixes vs the previous version:
  * Actually READS each RTL file's content (bounded per-file + total cap) instead
    of only listing paths.
  * Does NOT hard-truncate the MAS at 5000 chars: the MAS is included in full up
    to a generous cap, and beyond that is summarized to section headers so the
    reviewer still sees structure.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path

# Bounds (overridable via CLI) — keep the assembled prompt within a sane budget
# without silently dropping a whole file to a stub.
PER_FILE_KB = 64          # max KB read per RTL file
TOTAL_RTL_KB = 512        # max KB of RTL content across all files
MAS_KB = 128              # MAS full-text cap before section-summary fallback

# PLACEHOLDER_CR

ROLE_INSTRUCTIONS = {
    "ruthless": "Ruthless reviewer. Find every defect, no matter how minor. "
                "No compliments. Zero tolerance for style violations.",
    "linus": "Linus Torvalds. Direct, no-nonsense, technically harsh.",
    "balanced": "Senior engineer. Focus on correctness and safety; note style "
                "issues but don't block on them; acknowledge strengths.",
    "mentor": "Explain why each issue matters. Suggest fixes and best practices.",
}

# The reviewer must emit findings in this exact line format so parse_review.py can
# structure them against rtl_review_report.schema.json.
OUTPUT_FORMAT_INSTRUCTION = (
    "Emit each finding on its own block starting with a severity tag line:\n"
    "  [CRITICAL|HIGH|MEDIUM|LOW] <file>:<line> <category> - <one-line summary>\n"
    "  evidence: <quoted RTL / MAS snippet>\n"
    "  rationale: <why it matters>\n"
    "  action: <suggested fix>\n"
    "Use file:line from the RTL shown. Findings are ADVISORY (non-blocking) "
    "unless you explicitly append ' [BLOCKING]' to the severity tag line."
)


def _read_bounded(path: Path, per_file_kb: int) -> tuple[str, bool]:
    cap = per_file_kb * 1024
    data = path.read_text(errors="replace")
    if len(data) <= cap:
        return data, False
    return data[:cap], True


def _summarize_mas_sections(mas_text: str) -> str:
    """Fallback when MAS exceeds the full-text cap: keep section structure."""
    kept = []
    for ln in mas_text.splitlines():
        if re.match(r"^\s*#{1,6}\s", ln) or re.match(r"^\s*\"?(section|§|\d+\.\d)", ln, re.I):
            kept.append(ln.rstrip())
    return "\n".join(kept) if kept else mas_text[:MAS_KB * 1024]


def _resolve_from_filelist(rtl_dir: str, file_list: str) -> list:
    base = Path(rtl_dir)
    out = []
    for line in Path(file_list).read_text().splitlines():
        s = line.strip()
        if not s or s.startswith(("#", "//", "+")):
            continue
        for marker in ("#", "//"):
            idx = s.find(marker)
            if idx != -1:
                s = s[:idx].strip()
        if not s.endswith((".v", ".sv")):
            continue
        p = Path(s) if Path(s).is_absolute() else base / s
        if p.exists():
            out.append(p)
    return out


def build(rtl_dir: str, mas_path: str, role: str = "ruthless",
          file_list: str | None = None,
          per_file_kb: int = PER_FILE_KB, total_rtl_kb: int = TOTAL_RTL_KB) -> dict:
    # Resolve the RTL file set: prefer an explicit file_list, else rglob.
    rtl_files = []
    if file_list and Path(file_list).exists():
        rtl_files = _resolve_from_filelist(rtl_dir, file_list)
    if not rtl_files:
        rtl_files = sorted(Path(rtl_dir).rglob("*.sv")) + sorted(Path(rtl_dir).rglob("*.v"))

    # Read bounded content per file, respecting the total cap.
    total_cap = total_rtl_kb * 1024
    used = 0
    rtl_contents = []
    for f in rtl_files:
        if used >= total_cap:
            rtl_contents.append({"file": str(f), "content": "",
                                 "truncated": True, "omitted": True})
            continue
        content, truncated = _read_bounded(f, per_file_kb)
        if used + len(content) > total_cap:
            content = content[: max(0, total_cap - used)]
            truncated = True
        used += len(content)
        rtl_contents.append({"file": str(f), "content": content,
                             "truncated": truncated, "omitted": False})

    # MAS: full text up to cap, else section-summary (never a hard 5000 chop).
    mas_content = ""
    mas_summarized = False
    if mas_path and Path(mas_path).exists():
        raw = Path(mas_path).read_text(errors="replace")
        if len(raw) <= MAS_KB * 1024:
            mas_content = raw
        else:
            mas_content = _summarize_mas_sections(raw)
            mas_summarized = True

    return {
        "role": role,
        "role_instruction": ROLE_INSTRUCTIONS.get(role, ROLE_INSTRUCTIONS["balanced"]),
        "advisory": True,
        "review_mode": "advisory",
        "output_format_instruction": OUTPUT_FORMAT_INSTRUCTION,
        "files": [str(f) for f in rtl_files],
        "file_count": len(rtl_files),
        "rtl_contents": rtl_contents,
        "mas_content": mas_content,
        "mas_summarized": mas_summarized,
        "review_dimensions": ["correctness", "reset_cdc", "interface_protocol",
                              "reuse", "synthesis", "style", "traceability"],
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("rtl_dir")
    ap.add_argument("mas_path")
    ap.add_argument("role", nargs="?", default="ruthless")
    ap.add_argument("--file-list", default=None)
    ap.add_argument("--per-file-kb", type=int, default=PER_FILE_KB)
    ap.add_argument("--total-rtl-kb", type=int, default=TOTAL_RTL_KB)
    args = ap.parse_args()
    print(json.dumps(build(args.rtl_dir, args.mas_path, args.role,
                           file_list=args.file_list,
                           per_file_kb=args.per_file_kb,
                           total_rtl_kb=args.total_rtl_kb), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
