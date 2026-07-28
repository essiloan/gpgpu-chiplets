#!/home/s8/Babel/.venv/bin/python
"""Unified local-only keyword search across wiki, harness references, and PDF text cache."""
from __future__ import annotations
import argparse, json
from pathlib import Path
from frontmatter_utils import split_frontmatter, first_heading, relpath
SEARCH_PATTERNS = ["wiki/**/*.md", ".claude/references/*.md", ".claude/skills/*/references/*.md", ".claude/run_artifacts/knowledge_cache/pdf_text/*.txt"]

def load_synonyms(path: Path) -> dict[str, list[str]]:
    if not path.is_file(): return {}
    syn = {}; in_syn = False
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("synonyms:"): in_syn = True; continue
        if not in_syn or not line.startswith("  ") or ":" not in line: continue
        key, value = line.strip().split(":", 1); value = value.strip()
        if value.startswith("[") and value.endswith("]"): syn[key.lower()] = [v.strip().strip('"\'').lower() for v in value[1:-1].split(",") if v.strip()]
    return syn

def terms_for(query: str, synonyms: dict[str, list[str]]) -> list[str]:
    base = [q.lower() for q in query.split() if q.strip()] or ([query.strip().lower()] if query.strip() else [])
    terms = []
    for term in base: terms.append(term); terms.extend(synonyms.get(term, []))
    return sorted(dict.fromkeys(terms), key=len, reverse=True)

def snippet_for(text: str, terms: list[str]) -> str:
    lower_lines = text.lower().splitlines(); lines = text.splitlines()
    for idx, line in enumerate(lower_lines):
        if any(term in line for term in terms): return "\n".join(lines[max(0, idx - 1):min(len(lines), idx + 2)])[:800]
    return ""

def category_match(path: Path, category: str) -> bool:
    if not category: return True
    rel = str(path).replace("\\", "/")
    return f"wiki/{category}" in rel or f"/{category}/" in rel or category in rel

def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument("--root", default="."); ap.add_argument("--query", "--pattern", dest="query", required=True); ap.add_argument("--category", default=""); ap.add_argument("--max-results", type=int, default=20); ap.add_argument("--out", default=None); args = ap.parse_args()
    root = Path(args.root).resolve(); terms = terms_for(args.query, load_synonyms(root / ".claude/references/synonyms.yaml")); matches = []; seen = set()
    for pattern in SEARCH_PATTERNS:
        for path in root.glob(pattern):
            if path.name == "_catalog.md": continue
            if not path.is_file() or path in seen or not category_match(path, args.category): continue
            seen.add(path); text = path.read_text(encoding="utf-8", errors="replace"); lower = text.lower(); score = sum(lower.count(term) for term in terms)
            if score <= 0: continue
            meta, body, _ = split_frontmatter(text)
            matches.append({"path": relpath(path, root), "title": str(meta.get("title") or meta.get("name") or first_heading(body) or path.stem), "type": str(meta.get("type") or ("pdf-text-cache" if path.suffix == ".txt" else "note")), "score": score, "matched_terms": [term for term in terms if term in lower], "snippet": snippet_for(text, terms)})
    matches.sort(key=lambda item: item["score"], reverse=True)
    result = {"valid": True, "query": args.query, "expanded_terms": terms, "count": len(matches), "matches": matches[:args.max_results]}
    output = json.dumps(result, indent=2, ensure_ascii=False)
    if args.out:
        out = root / args.out; out.parent.mkdir(parents=True, exist_ok=True); out.write_text(output, encoding="utf-8")
    print(output); return 0
if __name__ == "__main__": raise SystemExit(main())
