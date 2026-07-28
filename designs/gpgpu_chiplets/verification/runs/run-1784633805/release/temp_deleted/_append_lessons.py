import json
p = "designs/gpgpu_chiplets/verification/runs/run-1784633805/release/release_decision.json"
d = json.load(open(p))
new = [
    "wiki/lessons/verification/toggle-handshake-cdc-mailbox-that-flips-only-once-is-a-permanent.md",
    "wiki/lessons/verification/untraced-requirement-blocker-may-be-a-verification-projection-bu.md",
]
for n in new:
    if n not in d["lessons_captured"]:
        d["lessons_captured"].append(n)
json.dump(d, open(p, "w"), indent=2)
print("lessons_captured now", len(d["lessons_captured"]))
