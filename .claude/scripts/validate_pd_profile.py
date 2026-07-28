#!/home/s8/Babel/.venv/bin/python
"""validate_pd_profile.py — orthogonal PD profile policy enforcer.

Mirrors validate_synth_profile.py for the physical-design stage. The 6 axes
(pd_profile.schema.json) are each gated on THEIR OWN evidence so an in-design DRC run can
never substitute for a foundry-deck signoff and a static-IR power run can never claim
dynamic closure. The allowed values are pinned to THIS server's toolchain reality:
standalone tempus/voltus/pegasus/quantus/modus are NOT on PATH → Innovus-integrated
timing/rail/extract/DRC + Conformal LEC, evidence-grade ceiling research_closure.

Fail-closed rules encoded here (refactor plan §3.6/§5.3/§8.5/§8.6/§13.5):
  physverify=in-design-innovus ⇒ foundry_deck_used must be False (in_design ceiling, not foundry)
  physverify=foundry-deck       ⇒ engine_status=PEGASUS_AVAILABLE required (else PV_ENGINE_UNAVAILABLE)
  power=rail-static             ⇒ power_closed must be False/null (static estimate, not closure)
  power=rail-dynamic            ⇒ activity_set_id required
  timing=post-route-*           ⇒ timing engine must be Innovus-integrated (standalone tempus absent)
  release_claim=research-gdsii  ⇒ in-design physverify + non-foundry claim accepted
  release_claim=foundry-signoff ⇒ requires foundry-deck PV + standalone Tempus + dynamic power —
                                  all unavailable here → CAPABILITY_BLOCKED fail-closed

Input: a PD profile dict (+ optional evidence dict carrying power/physverify/timing fields).
Output: {valid, checks:{axis:{pass,detail}}, reasons}. Used by the release step before fan-in.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

AXES = ["physical", "timing", "power", "physverify", "lec", "release_claim"]


def validate_profile(profiles: dict, evidence: dict | None = None) -> dict:
    evidence = evidence or {}
    checks: dict[str, dict] = {}
    reasons: list[str] = []

    def add(axis, ok, detail):
        checks[axis] = {"pass": bool(ok), "detail": detail}
        if not ok:
            reasons.append(f"{axis}: {detail}")

    # physical
    add("physical", profiles.get("physical") == "research-floorplan",
        f"profile={profiles.get('physical')}")

    # timing — Innovus-integrated only on this box (standalone tempus NOT on PATH)
    t = profiles.get("timing")
    t_ok = t in ("post-route-innovus-setup-hold", "post-route-ss-tt-ff-setup-hold")
    t_detail = f"profile={t}"
    if t == "post-route-ss-tt-ff-setup-hold":
        t_detail += " — SS/TT/FF MMMC via Innovus integrated timing (signoff scope)"
    # If evidence names the actual timing engine, it must NOT be standalone tempus here.
    te = evidence.get("timing_engine_actual")
    if te and "tempus" == str(te).lower() and not str(te).lower().startswith("innovus"):
        t_ok = False
        t_detail = f"standalone tempus engine ({te}) not available on this server — use Innovus integrated timing"
    add("timing", t_ok, t_detail)

    # power
    p = profiles.get("power")
    if p == "rail-static":
        pc = evidence.get("power_closed")
        add("power", pc is not True, f"rail-static must NOT claim closure (power_closed={pc}); standalone voltus absent")
    elif p == "rail-dynamic":
        act = evidence.get("activity_set_id")
        add("power", bool(act), f"rail-dynamic requires activity_set_id (VCD/FSDB) (got {act})")
    else:
        add("power", False, f"unknown power profile {p!r}")

    # physverify
    pv = profiles.get("physverify")
    if pv == "in-design-innovus":
        fdu = evidence.get("foundry_deck_used")
        add("physverify", fdu is not True,
            f"in-design-innovus must NOT claim a foundry deck (foundry_deck_used={fdu}); evidence_grade ceiling = in_design")
    elif pv == "foundry-deck":
        eng = evidence.get("engine_status")
        add("physverify", eng == "PEGASUS_AVAILABLE",
            f"foundry-deck requires PEGASUS_AVAILABLE (got {eng}); else PV_ENGINE_UNAVAILABLE fail-closed")
    else:
        add("physverify", False, f"unknown physverify profile {pv!r}")

    # lec — Conformal logical equivalence, NOT physical LVS
    lc = profiles.get("lec")
    if lc == "conformal-post-route":
        phys_lvs = evidence.get("lvs_physical_claim")
        add("lec", phys_lvs is not True,
            f"conformal-post-route is logical equivalence, NOT physical LVS (lvs_physical_claim={phys_lvs})")
    else:
        add("lec", False, f"unknown lec profile {lc!r}")

    # release_claim
    rc = profiles.get("release_claim")
    if rc == "research-gdsii":
        ok = (profiles.get("physverify") == "in-design-innovus"
              and evidence.get("foundry_deck_used") is not True)
        add("release_claim", ok,
            "research-gdsii accepts in-design physverify + Innovus-integrated closure (research_closure ceiling)")
    elif rc == "foundry-signoff":
        # Requires foundry-deck PV + standalone Tempus + dynamic power — all unavailable on this server.
        cap = evidence.get("capability", {})
        need = {"pegasus": cap.get("pegasus_available"), "tempus": cap.get("standalone_tempus_available"),
                "voltus": cap.get("standalone_voltus_available")}
        add("release_claim", False,
            f"foundry-signoff requires standalone Pegasus+Tempus+Voltus (all unavailable: {need}) → CAPABILITY_BLOCKED")
    else:
        add("release_claim", False, f"unknown release_claim {rc!r}")

    return {"valid": len(reasons) == 0, "checks": checks, "reasons": reasons,
            "summary": f"{sum(1 for c in checks.values() if c['pass'])}/{len(checks)} PD profile axes passed"}


def default_profiles() -> dict:
    """The research baseline the PD agent pins at preflight (refactor plan §13.5)."""
    return {
        "physical": "research-floorplan",
        "timing": "post-route-innovus-setup-hold",
        "power": "rail-static",
        "physverify": "in-design-innovus",
        "lec": "conformal-post-route",
        "release_claim": "research-gdsii",
        "required_corners": ["tt_0p77v_25c"],
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="PD orthogonal profile policy enforcer.")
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
