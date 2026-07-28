#!/home/s8/Babel/.venv/bin/python
"""Add minimal local-knowledge front matter to wiki Markdown files."""
from __future__ import annotations
import argparse
from datetime import date
from pathlib import Path
from frontmatter_utils import split_frontmatter, first_heading, dump_simple_frontmatter, as_list

ROOT_TYPE = {"cbb":"cbb-note","protocols":"protocol-note","interfaces":"interface-note","verification":"verification-pattern","synthesis":"synthesis-note","physical-design":"pd-pattern","pdk":"pdk-note","tools":"tool-note","design-patterns":"design-pattern","codingstyle":"coding-style","glossary":"glossary","source-digests":"source-digest","lessons":"lesson-note"}
FLOW_BY_ROOT = {"cbb":["architecture","rtl","verification"],"protocols":["architecture","mas","verification"],"interfaces":["architecture","mas","rtl","verification"],"verification":["verification","formal","cdc"],"synthesis":["synthesis"],"physical-design":["physical-design","sta","power","signoff"],"pdk":["synthesis","physical-design","sta","physverify"],"tools":["verification","synthesis","physical-design","signoff"],"design-patterns":["architecture","rtl","verification"],"codingstyle":["rtl","verification"],"glossary":["architecture"],"source-digests":["architecture"],"lessons":["architecture","rtl","verification","synthesis","physical-design","signoff"]}

def infer_type(rel: Path) -> str:
    if rel.name in {"README.md", "_taxonomy.md", "_catalog.md"}:
        return "index"
    return ROOT_TYPE.get(rel.parts[1] if len(rel.parts) > 1 else "", "source-digest")

def infer_tags(rel: Path) -> list[str]:
    root = rel.parts[1] if len(rel.parts) > 1 else "wiki"
    tags = ["area/digital-ic-design"]
    if root in {"tools", "physical-design", "synthesis"}: tags.append("area/eda-tools")
    if root == "protocols": tags.append("concept/protocol")
    if root == "cbb": tags.append("area/rtl")
    if root == "verification": tags.append("area/verification")
    if root == "design-patterns" and "gpgpu" in rel.parts: tags.extend(["concept/gpgpu", "status/design-relevant"])
    if root == "protocols" and "chiplet" in rel.parts: tags.extend(["area/chiplet", "concept/die-to-die-interconnect"])
    return sorted(dict.fromkeys(tags))

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--apply", action="store_true")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    today = date.today().isoformat()
    changed = []
    for path in sorted((root / "wiki").rglob("*.md")):
        rel = path.relative_to(root)
        if rel.name == "_catalog.md":
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        meta, body, _ = split_frontmatter(text)
        title = meta.get("title") or meta.get("name") or first_heading(body) or path.stem.replace("_", "-")
        root_name = rel.parts[1] if len(rel.parts) > 1 else "wiki"
        defaults = {
            "title": title,
            "type": meta.get("type") or infer_type(rel),
            "status": meta.get("status") or "draft",
            "scope": meta.get("scope") or "Babel/cadence_harness",
            "source_links": as_list(meta.get("source_links")) or [f"local:{rel}"],
            "source_quality": meta.get("source_quality") or "internal-derived",
            "last_verified": meta.get("last_verified") or today,
            "flow_stages": as_list(meta.get("flow_stages")) or FLOW_BY_ROOT.get(root_name, ["architecture"]),
            "topic_tags": as_list(meta.get("topic_tags")) or infer_tags(rel),
            "confidence": meta.get("confidence") or "medium",
        }
        ordered = defaults.copy()
        for key, value in meta.items():
            if key not in ordered:
                ordered[key] = value
        new_text = dump_simple_frontmatter(ordered) + body.lstrip("\n")
        if new_text != text:
            changed.append(str(rel))
            if args.apply:
                path.write_text(new_text, encoding="utf-8")
    print({"changed": changed, "count": len(changed), "applied": args.apply})
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
