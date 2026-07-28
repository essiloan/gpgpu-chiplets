#!/home/s8/Babel/.venv/bin/python
"""Validate local wiki front matter required by the knowledge architecture."""
from __future__ import annotations
import argparse, json
from pathlib import Path
from frontmatter_utils import split_frontmatter, as_list
REQUIRED = ["title", "type", "status", "confidence", "source_links", "topic_tags"]
VALID_CONFIDENCE = {"low", "medium", "high"}

def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument("--root", default="."); args = ap.parse_args()
    root = Path(args.root).resolve(); failures = []; checked = 0
    for path in sorted((root / "wiki").rglob("*.md")):
        rel = str(path.relative_to(root))
        if path.name == "_catalog.md": continue
        meta, _, had = split_frontmatter(path.read_text(encoding="utf-8", errors="replace")); checked += 1
        if not had:
            failures.append(f"missing-frontmatter:{rel}"); continue
        for key in REQUIRED:
            if key not in meta or meta.get(key) in ("", None, []): failures.append(f"missing-key:{rel}:{key}")
        if str(meta.get("confidence", "")) not in VALID_CONFIDENCE: failures.append(f"bad-confidence:{rel}:{meta.get('confidence')}")
        if not as_list(meta.get("source_links")): failures.append(f"empty-source-links:{rel}")
        if not as_list(meta.get("topic_tags")): failures.append(f"empty-topic-tags:{rel}")
    result = {"valid": not failures, "checked": checked, "failures": failures}
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["valid"] else 1
if __name__ == "__main__": raise SystemExit(main())
