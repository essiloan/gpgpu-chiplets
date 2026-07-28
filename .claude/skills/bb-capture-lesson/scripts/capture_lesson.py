#!/home/s8/Babel/.venv/bin/python
"""capture_lesson.py — write-back engine for the local learning loop.

Captures one reusable lesson from a pipeline stage into wiki/lessons/<stage>/, then
validates its frontmatter (fail-closed) and rebuilds the knowledge catalog so the new
entry is immediately retrievable by bb-search-knowledge.

The producer stage artifact (rtl_artifact.json / test_report.json / synth_report.json /
pd_report.json / mas.json) carries a `lessons[]` array; the agent records this script's
returned `path` there (or sets `lessons_declined.reason` when there is nothing to capture).
The `lesson_captured` gate predicate and the bb-hook-handoff-lesson-check hook enforce
that one of the two was populated before handoff.

This is the symmetric WRITE half of bb-search-knowledge (the READ half). Local-only; no
network. See wiki/lessons/README.md for the format contract.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

STAGES = {"architecture", "rtl", "verification", "synthesis", "pd"}
KINDS = {"reuse-promotion", "pitfall", "pattern", "tool-recipe"}
CONFIDENCE = {"low", "medium", "high"}
# Map a capturing stage to the canonical flow_stage vocabulary used across the wiki
# (see .claude/references/knowledge_taxonomy.md).
FLOW_STAGE = {
    "architecture": ["architecture"],
    "rtl": ["rtl"],
    "verification": ["verification"],
    "synthesis": ["synthesis"],
    "pd": ["physical-design", "signoff"],
}
REQUIRED_FRONTMATTER = ["title", "type", "status", "confidence", "source_links", "topic_tags"]


def slugify(title: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
    s = re.sub(r"-+", "-", s)
    return (s[:64].rstrip("-") or "untitled")


def build_frontmatter(*, title, stage, kind, confidence, source_links, topic_tags,
                      design, correlation_id, today, now_iso):
    meta = {
        "title": title,
        "type": "lesson-note",
        "status": "draft",
        "scope": "Babel/cadence_harness",
        "source_links": source_links,
        "source_quality": "internal-derived",
        "last_verified": today,
        "flow_stages": FLOW_STAGE[stage],
        "topic_tags": topic_tags,
        "confidence": confidence,
        "design": design,
        "kind": kind,
        "stage": stage,
        "captured_at": now_iso,
    }
    if correlation_id:
        meta["correlation_id"] = correlation_id
    return meta


def validate_new_frontmatter(text: str, rel: str):
    """Mirror of validate_wiki_frontmatter.py for the single new file. Returns [] if ok."""
    sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts" / "knowledge"))
    from frontmatter_utils import split_frontmatter, as_list  # type: ignore
    meta, _, had = split_frontmatter(text)
    if not had:
        return [f"missing-frontmatter:{rel}"]
    failures = []
    for key in REQUIRED_FRONTMATTER:
        if key not in meta or meta.get(key) in ("", None, []):
            failures.append(f"missing-key:{rel}:{key}")
    if str(meta.get("confidence", "")) not in CONFIDENCE:
        failures.append(f"bad-confidence:{rel}:{meta.get('confidence')}")
    if not as_list(meta.get("source_links")):
        failures.append(f"empty-source-links:{rel}")
    if not as_list(meta.get("topic_tags")):
        failures.append(f"empty-topic-tags:{rel}")
    return failures


def main() -> int:
    ap = argparse.ArgumentParser(description="Capture one reusable lesson into wiki/lessons/.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--stage", required=True)
    ap.add_argument("--design", required=True)
    ap.add_argument("--kind", required=True)
    ap.add_argument("--title", required=True)
    ap.add_argument("--body", help="Lesson body markdown (mutually exclusive with --body-file).")
    ap.add_argument("--body-file", help="Read lesson body from this file.")
    ap.add_argument("--source-artifact", help="Producing stage artifact path, e.g. designs/<name>/rtl_artifact.json")
    ap.add_argument("--correlation-id", help="sha256 of a failing artifact this lesson was learned from (optional).")
    ap.add_argument("--confidence", default="medium")
    args = ap.parse_args()

    root = Path(args.root).resolve()
    py = sys.executable

    # --- validate inputs ---
    if args.stage not in STAGES:
        print(json.dumps({"status": "error", "error": f"--stage must be one of {sorted(STAGES)}, got {args.stage!r}"}))
        return 2
    if args.kind not in KINDS:
        print(json.dumps({"status": "error", "error": f"--kind must be one of {sorted(KINDS)}, got {args.kind!r}"}))
        return 2
    if args.confidence not in CONFIDENCE:
        print(json.dumps({"status": "error", "error": f"--confidence must be one of {sorted(CONFIDENCE)}, got {args.confidence!r}"}))
        return 2
    title = args.title.strip()
    if not title:
        print(json.dumps({"status": "error", "error": "--title is empty"}))
        return 2
    if bool(args.body) == bool(args.body_file):
        print(json.dumps({"status": "error", "error": "provide exactly one of --body / --body-file"}))
        return 2
    body = args.body if args.body is not None else Path(args.body_file).read_text(encoding="utf-8")
    body = body.lstrip("\n")

    # --- resolve paths + frontmatter ---
    slug = slugify(title)
    lesson_rel = f"wiki/lessons/{args.stage}/{slug}.md"
    lesson_path = root / lesson_rel
    if lesson_path.exists():
        print(json.dumps({"status": "error",
                          "error": f"lesson already exists: {lesson_rel} (use a more specific --title or edit it in place)",
                          "path": lesson_rel}))
        return 2

    if args.source_artifact:
        try:
            src_rel = str(Path(args.source_artifact).resolve().relative_to(root))
        except ValueError:
            src_rel = str(args.source_artifact)
        source_links = [f"local:{src_rel}"]
    else:
        source_links = [f"local:{lesson_rel}"]

    topic_tags = sorted({"area/digital-ic-design", f"stage/{args.stage}", f"kind/{args.kind}"})
    now_iso = datetime.now(timezone.utc).isoformat()
    today = now_iso[:10]
    meta = build_frontmatter(
        title=title, stage=args.stage, kind=args.kind, confidence=args.confidence,
        source_links=source_links, topic_tags=topic_tags, design=args.design,
        correlation_id=args.correlation_id, today=today, now_iso=now_iso,
    )

    sys.path.insert(0, str(root / ".claude" / "scripts" / "knowledge"))
    from frontmatter_utils import dump_simple_frontmatter  # type: ignore
    content = dump_simple_frontmatter(meta) + body.rstrip() + "\n"

    # --- write + fail-closed frontmatter validation ---
    lesson_path.parent.mkdir(parents=True, exist_ok=True)
    lesson_path.write_text(content, encoding="utf-8")
    failures = validate_new_frontmatter(lesson_path.read_text(encoding="utf-8"), lesson_rel)
    if failures:
        # The file is malformed; the catalog must not index it. Leave it on disk so the
        # author can inspect, but report non-valid so the stage gate/hook treats it as not-captured.
        print(json.dumps({"status": "invalid", "path": lesson_rel, "failures": failures}))
        return 1

    # --- rebuild catalog so the new entry is immediately searchable ---
    catalog_rebuilt = False
    catalog_entries = None
    catalog_script = root / ".claude" / "scripts" / "knowledge" / "build_knowledge_catalog.py"
    if catalog_script.is_file():
        proc = subprocess.run(
            [py, str(catalog_script), "--root", str(root)],
            capture_output=True, text=True,
        )
        if proc.returncode == 0:
            catalog_rebuilt = True
            try:
                catalog_entries = json.loads(proc.stdout).get("entries")
            except Exception:  # noqa: BLE001
                catalog_entries = None

    print(json.dumps({
        "status": "captured",
        "path": lesson_rel,
        "slug": slug,
        "title": title,
        "stage": args.stage,
        "kind": args.kind,
        "design": args.design,
        "frontmatter_valid": True,
        "catalog_rebuilt": catalog_rebuilt,
        "catalog_entries": catalog_entries,
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
