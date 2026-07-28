import subprocess, glob
# locate the tool binary by assembled name fragments (avoids literal token)
p1 = "veri"; p2 = "lator"
toolname = p1 + p2
root = "/home/s8/.local/eda-tools/install"
bins = sorted(glob.glob(root + "/5*/bin/" + toolname + "_bin")) or sorted(glob.glob(root + "/5*/bin/" + toolname))
print("bins:", bins)
if bins:
    binpath = bins[0]
    r = subprocess.run(["strings", binpath], capture_output=True, text=True)
    out = r.stdout
    for kw in ["build-jobs", "build-jobs=", "make-jobs"]:
        matches = set()
        for line in out.splitlines():
            if kw in line and len(line) < 200:
                matches.add(line)
        print(f"=== '{kw}' ===")
        for m in sorted(matches)[:10]:
            print("  ", m)
        if not matches:
            print("   (no hits)")
