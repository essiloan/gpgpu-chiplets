#!/home/s8/Babel/.venv/bin/python
"""toggle_by_module.py — group uncovered toggle points by (file, signal-root) to see whether
the gap is a few giant frozen arrays (structural) or broad shallow stimulus gaps (fixable)."""
import sys, re, collections, pathlib
dat = pathlib.Path(sys.argv[1])
by_file = collections.Counter(); by_file_cov = collections.Counter()
by_root = collections.Counter()
for ln in dat.read_text(errors="replace").splitlines():
    if not ln.startswith("C"): continue
    m = re.match(r"^C\s+'(.*)'\s+(\d+)\s*$", ln)
    if not m: continue
    key, cnt = m.group(1), int(m.group(2))
    if "toggle" not in key: continue
    f = re.search(r"\x02([^\x01]*\.sv)\x01", key)
    fn = pathlib.Path(f.group(1)).name if f else "?"
    o = re.search(r"o\x02([^\x01]*)", key)
    sig = o.group(1) if o else "?"
    root = re.sub(r"\[\d+\].*$", "[]", sig).split(":")[0]
    by_file[fn] += 1
    if cnt > 0: by_file_cov[fn] += 1
    else: by_root[f"{fn}::{root}"] += 1

print("=== toggle points by file (covered/total) ===")
for fn, tot in by_file.most_common():
    print(f"  {by_file_cov[fn]:5d}/{tot:5d}  {100.0*by_file_cov[fn]/tot:5.1f}%  {fn}")
print("\n=== top 20 uncovered signal-roots (file::signal[]) ===")
for r, n in by_root.most_common(20):
    print(f"  {n:5d}  {r[:80]}")
