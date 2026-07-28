import sys
sys.path.insert(0, "/home/s8/Babel/.claude/scripts")
import validate_architecture_fanin as F  # noqa: E402

rdir = "/home/s8/Babel/designs/gpgpu_chiplets/architecture/reports"
reports = F._load_reports(rdir)
print("=== _load_reports discovered stages -> candidate_id ===")
for stg, rec in reports.items():
    print(f"  {stg:<12} <- cid={F._candidate_id(rec)} (report stage field={rec.get('stage')})")
fin = F.check_fanin(reports)
print("\n=== check_fanin ===")
print("  valid:", fin["valid"])
print("  summary.candidate_id:", fin["summary"]["candidate_id"])
won = "coverage(ARCH-C-0005)" if F._candidate_id(reports.get("system", {})) == "ARCH-C-0005" else "system(ARCH-C-0004)"
print("  system slot won by:", won)

print("\n=== load_reports_strict (NEW) ===")
strict = F.load_reports_strict(rdir)
print("  errors:", strict["errors"])
print("  stages:", sorted(strict["reports"].keys()))
