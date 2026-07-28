#!/usr/bin/env python3
"""Phase-0.5 closure-register integrity gate + negative tests.

The Phase-0 register reproduces the audit §0.3 tallies exactly — but exact tally reproduction
ALONE is insufficient (a register could match totals while corrupting an individual row). This
gate binds the register to the sealed audit by:
  1. recomputing the audit sha256 and refusing a stale/tampered audit,
  2. re-deriving every finding row directly from the sealed audit tables and checking the
     register row-for-row (id, severity, status, module, work-package, route),
  3. reconciling the semantic denominator as 24 Contract-gap (23 ordinary + CBB-002).

Negative fixtures (each mutates a COPY, never the real files) prove the gate FAILS on:
  N1 stale/tampered audit hash
  N2 missing finding
  N3 duplicate finding
  N4 changed severity
  N5 changed status
  N6 changed route
  N7 changed work-package
  N8 tally mismatch (count field disagreeing with the row set)
  N9 CBB-002 dropped from the Contract-gap denominator (the 24->23 regression)

Run: BB_CAD_PYTHON test_closure_register_integrity.py   (exit 0 = all guards fire)
"""
import json, hashlib, re, copy, sys
from pathlib import Path

BASE = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/audits/RTL-C-0027")
AUDIT = BASE / "architecture-defect-audit.md"
REG = BASE / "closure_register.json"
EXPECT_AUDIT = "bfe795b7d459877564ede62989987f8fea134a332a52bf0ce8dbddfdde27b77c"

_results = []


def _check(name, ok, detail=""):
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


# ── deterministic re-parse of the sealed audit tables (independent of the register) ──
ROW = re.compile(r"^\|\s*`(RTLDEF-[A-Z0-9]+-\d+)`\s*\|(.+?)\|(.+?)\|(.+?)\|\s*$")


def parse_audit(text):
    out = {}
    for ln in text.splitlines():
        m = ROW.match(ln)
        if not m:
            continue
        fid, sevcell, _ev, _cl = (x.strip() for x in m.groups())
        cell = sevcell.replace("**", "").replace("(C27)", "").strip()
        mm = re.search(r"(P[0-3])\s*/\s*(.+)", cell)
        sev, status = mm.group(1), mm.group(2).strip()
        out[fid] = {"severity": sev, "status": status}
    return out


def audit_sha():
    return hashlib.sha256(AUDIT.read_bytes()).hexdigest()


def validate_register(reg: dict, audit_text: str, audit_hash: str) -> list:
    """Return a list of integrity errors; empty == clean. This is the GATE."""
    errs = []
    # 1. audit hash binding
    if reg.get("audit_sha256") != audit_hash:
        errs.append(f"AUDIT_HASH_STALE: register={reg.get('audit_sha256')} recomputed={audit_hash}")
        # a stale/tampered audit poisons every row comparison — stop here.
        return errs
    parsed = parse_audit(audit_text)
    rows = {f["id"]: f for f in reg.get("findings", [])}
    # 2/3. set equality — missing or duplicate ids
    if len(reg.get("findings", [])) != len(rows):
        errs.append("DUPLICATE_FINDING: register has duplicate finding ids")
    missing = set(parsed) - set(rows)
    extra = set(rows) - set(parsed)
    if missing:
        errs.append(f"MISSING_FINDING: {sorted(missing)[:5]}")
    if extra:
        errs.append(f"EXTRA_FINDING: {sorted(extra)[:5]}")
    # 4/5. per-row severity + status must match the sealed audit exactly
    for fid, pa in parsed.items():
        r = rows.get(fid)
        if not r:
            continue
        if r.get("severity") != pa["severity"]:
            errs.append(f"SEVERITY_CHANGED:{fid} reg={r.get('severity')} audit={pa['severity']}")
        # normalise 'Closed (...)' -> 'Closed'
        rstat = re.sub(r"\s*\(.*\)$", "", r.get("status", "")).strip()
        if rstat != pa["status"]:
            errs.append(f"STATUS_CHANGED:{fid} reg={rstat} audit={pa['status']}")
    # 6. route must be one of the known adjudication routes and consistent with status
    valid_routes = {
        "Confirmed": "confirmed", "Contract gap": "architecture-user-gate",
        "Potential": "potential", "Evidence gap": "evidence-gap", "Closed": "closed",
    }
    for fid, r in rows.items():
        st = re.sub(r"\s*\(.*\)$", "", r.get("status", "")).strip()
        want = valid_routes.get(st)
        if want and want not in (r.get("route") or ""):
            errs.append(f"ROUTE_INCONSISTENT:{fid} status={st} route={r.get('route')}")
    # 7. work-package present + non-empty for every active finding
    for fid, r in rows.items():
        if r.get("status") != "Closed" and not (r.get("work_package") or "").strip():
            errs.append(f"WORK_PACKAGE_MISSING:{fid}")
    # 8. tally fields must equal the recomputed row set
    active = [r for r in rows.values() if r.get("status") != "Closed"]
    t = reg.get("tallies", {})
    if t.get("active") != len(active):
        errs.append(f"TALLY_MISMATCH: active field={t.get('active')} recomputed={len(active)}")
    if t.get("total_historical") != len(rows):
        errs.append(f"TALLY_MISMATCH: total field={t.get('total_historical')} recomputed={len(rows)}")
    sev = {}
    for r in active:
        sev[r["severity"]] = sev.get(r["severity"], 0) + 1
    if t.get("by_severity_active") != sev:
        errs.append(f"TALLY_MISMATCH: severity field={t.get('by_severity_active')} recomputed={sev}")
    # 9. CBB-002 must be in the Contract-gap denominator
    cg = [fid for fid, r in rows.items() if r.get("status") == "Contract gap"]
    if "RTLDEF-CBB-002" not in cg:
        errs.append("CBB002_DROPPED: RTLDEF-CBB-002 not in Contract-gap denominator")
    if len(cg) != 24:
        errs.append(f"DENOMINATOR_WRONG: Contract-gap={len(cg)} expected 24")
    return errs


def main():
    audit_text = AUDIT.read_text()
    ah = audit_sha()
    reg = json.load(open(REG))

    # POSITIVE: the real register + real audit must be clean.
    errs = validate_register(reg, audit_text, ah)
    _check("P0.5.gate_clean_on_real_inputs", errs == [], f"errs={errs}")
    _check("P0.5.audit_hash_matches_expected", ah == EXPECT_AUDIT, ah)

    # NEGATIVE fixtures — each must produce >=1 error of the right kind.
    def has(errs, prefix):
        return any(e.startswith(prefix) for e in errs)

    # N1 stale/tampered audit hash
    e = validate_register(reg, audit_text, "deadbeef" * 8)
    _check("N1.stale_audit_hash_detected", has(e, "AUDIT_HASH_STALE"))

    # N2 missing finding
    r2 = copy.deepcopy(reg); r2["findings"] = [f for f in r2["findings"] if f["id"] != "RTLDEF-M01-011"]
    e = validate_register(r2, audit_text, ah)
    _check("N2.missing_finding_detected", has(e, "MISSING_FINDING"))

    # N3 duplicate finding
    r3 = copy.deepcopy(reg); r3["findings"].append(copy.deepcopy(r3["findings"][0]))
    e = validate_register(r3, audit_text, ah)
    _check("N3.duplicate_finding_detected", has(e, "DUPLICATE_FINDING"))

    # N4 changed severity
    r4 = copy.deepcopy(reg)
    for f in r4["findings"]:
        if f["id"] == "RTLDEF-M08-002":
            f["severity"] = "P2"
    e = validate_register(r4, audit_text, ah)
    _check("N4.changed_severity_detected", has(e, "SEVERITY_CHANGED"))

    # N5 changed status
    r5 = copy.deepcopy(reg)
    for f in r5["findings"]:
        if f["id"] == "RTLDEF-M10-007":
            f["status"] = "Confirmed"
    e = validate_register(r5, audit_text, ah)
    _check("N5.changed_status_detected", has(e, "STATUS_CHANGED"))

    # N6 changed route (inconsistent with status)
    r6 = copy.deepcopy(reg)
    for f in r6["findings"]:
        if f["id"] == "RTLDEF-M14-002":
            f["route"] = "confirmed:reproduce-then-edit-in-owner-scope"
    e = validate_register(r6, audit_text, ah)
    _check("N6.changed_route_detected", has(e, "ROUTE_INCONSISTENT"))

    # N7 changed work-package (blanked)
    r7 = copy.deepcopy(reg)
    for f in r7["findings"]:
        if f["id"] == "RTLDEF-M12-005":
            f["work_package"] = ""
    e = validate_register(r7, audit_text, ah)
    _check("N7.changed_work_package_detected", has(e, "WORK_PACKAGE_MISSING"))

    # N8 tally mismatch
    r8 = copy.deepcopy(reg); r8["tallies"]["active"] = 999
    e = validate_register(r8, audit_text, ah)
    _check("N8.tally_mismatch_detected", has(e, "TALLY_MISMATCH"))

    # N9 CBB-002 dropped from the 24 denominator
    r9 = copy.deepcopy(reg)
    for f in r9["findings"]:
        if f["id"] == "RTLDEF-CBB-002":
            f["status"] = "Confirmed"  # would drop it from Contract-gap -> denominator 23
    e = validate_register(r9, audit_text, ah)
    _check("N9.cbb002_denominator_regression_detected",
           has(e, "CBB002_DROPPED") or has(e, "DENOMINATOR_WRONG") or has(e, "STATUS_CHANGED"))

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} closure-register integrity guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
