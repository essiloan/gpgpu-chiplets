#!/home/s8/Babel/.venv/bin/python
"""Execute CBB search and return matches over wiki/cbb/.

CLI (primary, matches SKILL.md):
    run_search.py --pattern <kw> [--max-results N] [--project-dir DIR] [--out FILE]
Legacy (still supported):
    run_search.py <query.json> <project_dir>

Engine: prefers **ripgrep** (`rg -i -F -c`) for per-file keyword scoring when
available (faster, scales beyond the small wiki, matches the SKILL.md docs); falls
back to a pure-Python `rglob` scan if `rg` is not on PATH.
"""
from __future__ import annotations
import argparse
import json
import shutil
import subprocess
from pathlib import Path

DEFAULT_PATHS = ["wiki/cbb/"]


def _rg_search(keywords: list[str], search_paths: list[str], base: Path) -> list[dict] | None:
    """Ripgrep fast path. Returns sorted matches, or None if rg unavailable/erroded."""
    if shutil.which("rg") is None or not keywords:
        return None
    scores: dict[str, int] = {}
    for sp in search_paths:
        d = base / sp
        if not d.exists():
            continue
        for kw in keywords:
            try:
                proc = subprocess.run(
                    ["rg", "-i", "-F", "-c", "--", kw, str(d)],
                    capture_output=True, text=True, timeout=30,
                )
            except Exception:  # noqa: BLE001 — rg hiccup → fall back to Python
                return None
            for line in proc.stdout.splitlines():
                p, _, c = line.rpartition(":")
                if not p:
                    continue
                try:
                    cnt = int(c)
                except ValueError:
                    continue
                try:
                    rel = str(Path(p).resolve().relative_to(base.resolve()))
                except ValueError:
                    rel = p
                scores[rel] = scores.get(rel, 0) + cnt
    matches = [{"name": Path(p).stem, "path": p, "score": s} for p, s in scores.items() if s > 0]
    matches.sort(key=lambda x: x["score"], reverse=True)
    return matches


def _python_search(keywords: list[str], search_paths: list[str], base: Path):
    """Fallback: pure-Python rglob over *.md with in-memory keyword scoring."""
    matches = []
    searched_dirs = 0
    errors = []
    for sp in search_paths:
        search_dir = base / sp
        if not search_dir.exists():
            errors.append(f"missing search path: {sp}")
            continue
        try:
            for f in search_dir.rglob("*.md"):
                try:
                    content = f.read_text(errors="replace").lower()
                except OSError as e:
                    errors.append(f"unreadable file {f}: {e}")
                    continue
                score = sum(1 for kw in keywords if kw in content)
                if score > 0:
                    matches.append({"name": f.stem, "path": str(f.relative_to(base)), "score": score})
            searched_dirs += 1
        except OSError as e:
            errors.append(f"unreadable dir {sp}: {e}")
    matches.sort(key=lambda x: x["score"], reverse=True)
    return matches, searched_dirs, errors


def search(query: dict, project_dir: str) -> dict:
    search_paths = query.get("search_paths") or DEFAULT_PATHS
    keywords = query.get("query", "").lower().split()
    base = Path(project_dir)
    errors: list[str] = []

    # Prefer ripgrep; fall back to Python rglob.
    matches = _rg_search(keywords, search_paths, base)
    searched_dirs = 1
    if matches is None:
        matches, searched_dirs, errors = _python_search(keywords, search_paths, base)

    # Mark missing search paths in both paths for parity.
    if not errors:
        errors = [f"missing search path: {sp}" for sp in search_paths if not (base / sp).exists()]

    if searched_dirs == 0 and not matches:
        status = "search_error"
    elif matches:
        status = "found"
    else:
        status = "not_found"

    return {
        "status": status,
        "matches": matches[:query.get("max_results", 10)],
        "total": len(matches),
        "errors": errors,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Search wiki/cbb/ for reusable CBBs.")
    ap.add_argument("--pattern", help="keyword(s) to search (space-separated)")
    ap.add_argument("--max-results", type=int, default=10)
    ap.add_argument("--project-dir", default=".")
    ap.add_argument("--out", default=None, help="also write JSON result to this file")
    ap.add_argument("query_json", nargs="?", default=None, help="legacy positional query.json")
    ap.add_argument("legacy_project", nargs="?", default=None, help="legacy positional project_dir")
    args = ap.parse_args()

    if args.pattern:
        query = {"query": args.pattern, "search_paths": DEFAULT_PATHS, "max_results": args.max_results}
        proj = args.project_dir
    elif args.query_json:
        with open(args.query_json) as f:
            query = json.load(f)
        proj = args.legacy_project or args.project_dir
    else:
        ap.error("either --pattern or a positional query.json is required")

    result = search(query, proj)
    text = json.dumps(result, indent=2)
    if args.out:
        Path(args.out).parent.mkdir(parents=True, exist_ok=True)
        Path(args.out).write_text(text)
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
