#!/home/s8/Babel/.venv/bin/python
"""analyze_toggle.py — parse a coverage.dat and report which signals hold uncovered toggle
points, to judge whether the toggle target is a stimulus gap (fixable) or structural."""
import sys, re, collections, pathlib

dat = pathlib.Path(sys.argv[1])
lines = dat.read_text(errors="replace").splitlines()

tot = cov = 0
uncovered_by_sig = collections.Counter()
covered_by_sig = collections.Counter()
for ln in lines:
    if not ln.startswith("C"):
        continue
    # verilator format: C '<...keyed fields...>' <count>
    m = re.match(r"^C\s+'(.*)'\s+(\d+)\s*$", ln)
    if not m:
        continue
    key, cnt = m.group(1), int(m.group(2))
    fields = dict(re.findall(r"\x01?([a-z])\x02?([^\x01]*)", key)) if "\x01" in key else {}
    page = fields.get("n", "") or key
    # page type: verilator encodes page in 'page' via \x01 fields; fall back to substring
    is_toggle = ("toggle" in key)
    if not is_toggle:
        continue
    tot += 1
    # signal name: field 'o' or the comment portion
    sig = fields.get("o") or fields.get("f") or key[:60]
    if cnt > 0:
        cov += 1; covered_by_sig[sig] += 1
    else:
        uncovered_by_sig[sig] += 1

print(f"toggle points: total={tot} covered={cov} pct={100.0*cov/tot if tot else 0:.1f}%")
print(f"distinct signals with UNCOVERED toggles: {len(uncovered_by_sig)}")
print("top 25 signals by uncovered-toggle count:")
for sig, n in uncovered_by_sig.most_common(25):
    print(f"  {n:4d}  {sig[:90]}")
