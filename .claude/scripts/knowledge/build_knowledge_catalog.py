#!/home/s8/Babel/.venv/bin/python
"""Build a deterministic local knowledge catalog from wiki and harness references."""
from __future__ import annotations
import argparse, json
from datetime import datetime, timezone
from pathlib import Path
from frontmatter_utils import split_frontmatter, first_heading, headings, as_list, relpath
DEFAULT_GLOBS = ["wiki/**/*.md", ".claude/references/*.md", ".claude/skills/*/references/*.md"]

def infer_type(path: Path) -> str:
    parts = path.parts
    if "wiki" in parts:
        idx = parts.index("wiki")
        if len(parts) > idx + 1:
            return {"cbb":"cbb-note","protocols":"protocol-note","interfaces":"interface-note","verification":"verification-pattern","synthesis":"synthesis-note","physical-design":"pd-pattern","pdk":"pdk-note","tools":"tool-note","design-patterns":"design-pattern","codingstyle":"coding-style","glossary":"glossary","source-digests":"source-digest"}.get(parts[idx+1], "wiki-note")
    if ".claude" in parts and "references" in parts: return "harness-reference"
    return "note"

def entry_for(path: Path, root: Path) -> dict:
    text = path.read_text(encoding="utf-8", errors="replace"); meta, body, _ = split_frontmatter(text)
    return {"path": relpath(path, root), "title": str(meta.get("title") or meta.get("name") or first_heading(body) or path.stem), "type": str(meta.get("type") or infer_type(path)), "status": str(meta.get("status") or "unknown"), "confidence": str(meta.get("confidence") or "unknown"), "source_quality": str(meta.get("source_quality") or "unknown"), "topic_tags": as_list(meta.get("topic_tags") or meta.get("tags")), "flow_stages": as_list(meta.get("flow_stages")), "source_links": as_list(meta.get("source_links")), "headings": headings(body), "bytes": path.stat().st_size}

def write_markdown(catalog: dict, out: Path) -> None:
    lines = ["---", 'title: "Generated Local Knowledge Catalog"', "type: index", "status: reviewed", 'scope: "Babel/cadence_harness"', 'source_links: [".claude/scripts/knowledge/build_knowledge_catalog.py"]', "source_quality: generated-cache", f"last_verified: {catalog['generated_at'][:10]}", "flow_stages: [architecture, rtl, verification, synthesis, physical-design, signoff]", "topic_tags: [area/digital-ic-design, area/eda-tools]", "confidence: high", "---", "", "# Generated Local Knowledge Catalog", "", f"Generated at: `{catalog['generated_at']}`", "", "This file is generated from local Markdown sources. Rebuild it rather than editing by hand.", "", "| Path | Type | Status | Confidence | Title |", "|---|---|---|---|---|"]
    for e in catalog["entries"]:
        title = str(e["title"]).replace("|", "\\|")
        lines.append(f"| `{e['path']}` | {e['type']} | {e['status']} | {e['confidence']} | {title} |")
    out.parent.mkdir(parents=True, exist_ok=True); out.write_text("\n".join(lines) + "\n", encoding="utf-8")

def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument("--root", default="."); ap.add_argument("--write-json", default=".claude/run_artifacts/knowledge_index/catalog.json"); ap.add_argument("--write-md", default="wiki/_catalog.md"); args = ap.parse_args()
    root = Path(args.root).resolve(); paths = []
    for pattern in DEFAULT_GLOBS: paths.extend(root.glob(pattern))
    unique = []; seen = set()
    for p in sorted(paths):
        if p.is_file() and p.suffix == ".md" and p not in seen and p.name != "_catalog.md": seen.add(p); unique.append(p)
    catalog = {"generated_at": datetime.now(timezone.utc).isoformat(), "root": str(root), "entries": [entry_for(p, root) for p in unique]}
    jp = root / args.write_json; jp.parent.mkdir(parents=True, exist_ok=True); jp.write_text(json.dumps(catalog, indent=2, ensure_ascii=False), encoding="utf-8")
    write_markdown(catalog, root / args.write_md)
    print(json.dumps({"valid": True, "entries": len(catalog["entries"]), "json": args.write_json, "markdown": args.write_md}, indent=2, ensure_ascii=False)); return 0
if __name__ == "__main__": raise SystemExit(main())
