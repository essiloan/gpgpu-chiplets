#!/home/s8/Babel/.venv/bin/python
"""validate_synth_profile.py — orthogonal synthesis profile policy enforcer.

The prior single `profile` field conflated DFT, timing views, power method, low-power
intent and release caliber (refactor plan §4.19). Synthesis splits them into 6 orthogonal
axes (synthesis_profile.schema.json); this script enforces that EACH axis is gated on ITS
OWN evidence and that a DFT research status / vectorless power estimate can never
substitute for production-DFT / activity-driven-power / power-closure evidence.

Fail-closed rules this script encodes (refactor plan §9.4/§9.7/§16):
  dft=architecture-readiness ⇒ manufacturing_test_claim=prohibited (never a production pass)
  dft=production-test ⇒ engine_status=MODUS_AVAILABLE required (else DFT_ENGINE_UNAVAILABLE)
  power=vectorless-estimate ⇒ power_closed must be False/null (estimate, not closure)
  power=activity-driven ⇒ an activity_set_id must be present
  low_power=power-intent ⇒ a conformal_low_power verdict must be present
  release_claim=synthesis-ppa-closed ⇒ activity-driven power + comparable scope + total!=null

Input: a synthesis profile dict (+ an optional evidence dict carrying the power/dft fields).
Output: {valid, checks:{axis:{pass,detail}}, reasons}. Used by the release worker before
fan-in and by tests/test_synth_stage0.py group 11.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

AXES = ["functional", "timing", "power", "low_power", "dft", "release_claim"]


def validate_profile(profiles: dict, evidence: dict | None = None) -> dict:
    evidence = evidence or {}
    checks: dict[str, dict] = {}
    reasons: list[str] = []

    def add(axis, ok, detail):
        checks[axis] = {"pass": bool(ok), "detail": detail}
        if not ok:
            reasons.append(f"{axis}: {detail}")

    # functional
    add("functional", profiles.get("functional") == "research-functional",
        f"profile={profiles.get('functional')}")

    # timing
    t = profiles.get("timing")
    t_ok = t in ("synth-tt-setup-hold", "synth-ss-tt-ff-setup-hold")
    t_detail = f"profile={t}"
    if t == "synth-ss-tt-ff-setup-hold":
        t_detail += " — SS/TT/FF routed views are PD/signoff scope; synthesis reports pre-layout only"
    add("timing", t_ok, t_detail)

    # power
    p = profiles.get("power")
    if p == "vectorless-estimate":
        pc = evidence.get("power_closed")
        add("power", pc is not True, f"vectorless estimate must NOT claim closure (power_closed={pc})")
    elif p == "activity-driven":
        act = evidence.get("activity_set_id")
        add("power", bool(act), f"activity-driven requires activity_set_id (got {act})")
    else:
        add("power", False, f"unknown power profile {p!r}")

    # low_power
    lp = profiles.get("low_power")
    if lp == "clock-gating-only":
        upf = evidence.get("upf_cpf_hash")
        add("low_power", not upf, f"clock-gating-only baseline must not fabricate UPF/CPF (upf_cpf_hash={upf})")
    elif lp == "power-intent":
        clp = evidence.get("conformal_low_power_verdict")
        add("low_power", clp in ("passed",), f"power-intent requires Conformal Low Power verdict=passed (got {clp})")
    else:
        add("low_power", False, f"unknown low_power profile {lp!r}")

    # dft
    d = profiles.get("dft")
    if d == "architecture-readiness":
        claim = evidence.get("manufacturing_test_claim")
        add("dft", claim == "prohibited", f"architecture-readiness requires manufacturing_test_claim=prohibited (got {claim})")
    elif d == "production-test":
        eng = evidence.get("engine_status")
        add("dft", eng == "MODUS_AVAILABLE",
            f"production-test requires MODUS_AVAILABLE (got {eng}); else DFT_ENGINE_UNAVAILABLE fail-closed")
    else:
        add("dft", False, f"unknown dft profile {d!r}")

    # release_claim
    rc = profiles.get("release_claim")
    if rc == "ready-for-pd-research":
        add("release_claim", profiles.get("power") in ("vectorless-estimate", "activity-driven"),
            "ready-for-pd-research accepts vectorless/activity-driven power with power_closed=false")
    elif rc == "synthesis-ppa-closed":
        cond = (profiles.get("power") == "activity-driven"
                and evidence.get("power_closed") is True
                and evidence.get("scope_reconciliation_status") == "comparable"
                and evidence.get("power_total_mw") is not None)
        add("release_claim", cond,
            "synthesis-ppa-closed requires activity-driven power_closed=true + comparable scope + total!=null")
    else:
        add("release_claim", False, f"unknown release_claim {rc!r}")

    return {"valid": len(reasons) == 0, "checks": checks, "reasons": reasons,
            "summary": f"{sum(1 for c in checks.values() if c['pass'])}/{len(checks)} profile axes passed"}


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis orthogonal profile policy enforcer.")
    ap.add_argument("--profiles-json", required=True)
    ap.add_argument("--evidence-json", default=None)
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    profiles = json.loads(Path(args.profiles_json).read_text())
    evidence = json.loads(Path(args.evidence_json).read_text()) if args.evidence_json else {}
    r = validate_profile(profiles, evidence)
    print(json.dumps(r, indent=2 if args.pretty else None))
    return 0 if r["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
