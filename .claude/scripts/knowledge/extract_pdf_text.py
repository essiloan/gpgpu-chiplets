#!/home/s8/Babel/.venv/bin/python
"""Extract local PDF text into a rebuildable cache for local-only search."""
from __future__ import annotations
import argparse, hashlib, json, shutil, subprocess
from pathlib import Path

def safe_name(rel: str) -> str:
    return "".join(ch if ch.isalnum() or ch in ".-_" else "_" for ch in rel)

def extract_with_pdftotext(pdf: Path, out: Path) -> tuple[bool, str]:
    exe = shutil.which("pdftotext")
    if not exe: return False, "pdftotext-not-found"
    proc = subprocess.run([exe, "-layout", "-nopgbrk", str(pdf), str(out)], text=True, capture_output=True, timeout=180)
    if proc.returncode != 0: return False, (proc.stderr or proc.stdout or "pdftotext-failed")[:500]
    return True, "pdftotext"

def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument("--root", default="."); ap.add_argument("--pdf-root", default="wiki"); ap.add_argument("--out-dir", default=".claude/run_artifacts/knowledge_cache/pdf_text"); args = ap.parse_args()
    root = Path(args.root).resolve(); pdf_root = root / args.pdf_root; out_dir = root / args.out_dir; out_dir.mkdir(parents=True, exist_ok=True)
    results = []; failures = []
    for pdf in sorted(pdf_root.rglob("*.pdf")):
        rel = str(pdf.relative_to(root)); out = out_dir / (safe_name(rel) + ".txt")
        ok, engine = extract_with_pdftotext(pdf, out)
        if ok:
            digest = hashlib.sha256(pdf.read_bytes()).hexdigest(); body = out.read_text(encoding="utf-8", errors="replace")
            header = f"# Extracted PDF text cache\nsource: {rel}\nsha256: {digest}\nengine: {engine}\n\n"; out.write_text(header + body, encoding="utf-8")
            results.append({"source": rel, "out": str(out.relative_to(root)), "engine": engine, "bytes": out.stat().st_size})
        else: failures.append({"source": rel, "error": engine})
    result = {"valid": not failures, "extracted": results, "failures": failures}; print(json.dumps(result, indent=2, ensure_ascii=False)); return 0 if result["valid"] else 1
if __name__ == "__main__": raise SystemExit(main())
