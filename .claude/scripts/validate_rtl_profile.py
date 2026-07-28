#!/home/s8/Babel/.venv/bin/python
"""validate_rtl_profile.py — validate an rtl_profile JSON against the schema + internal
consistency rules.

Two layers, both fail-closed:
  1. Schema: jsonschema.Draft7Validator against rtl_profile.schema.json (enum/required).
  2. Internal consistency: the orthogonal claim axes must not lie. A syntax-only pass can
     never masquerade as a formally-linted release. Rules:
       - release_claim=formal-lint    REQUIRES superlint=formal.
       - release_claim=structural-lint REQUIRES superlint in {structural, formal}.
       - release_claim in {structural-lint, formal-lint} REQUIRES compile_elab=required
         (a lint claim above compile-only must be built on a clean integrated elaboration).
       - release_claim=compile-only    REQUIRES compile_elab=required (the elaboration is
         the evidence the claim rests on).
       - compile_elab=disabled is incompatible with ANY release_claim above nothing —
         it caps evidence below compile-elaborated, so only... there is no lower claim, so
         disabled is always inconsistent with the three release_claim values (all of which
         need at least a compile-elaborated base). Reported explicitly.

Exit non-zero + a reasons[] list on any violation.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

SCHEMA_NAME = "rtl_profile.schema.json"


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / SCHEMA_NAME).is_file():
            return anc
    return Path.cwd()


def _schema_path() -> Path:
    return _harness_root() / ".claude" / "schemas" / SCHEMA_NAME


def schema_errors(profile: dict) -> list[str]:
    sp = _schema_path()
    if not sp.is_file():
        return [f"SCHEMA_NOT_FOUND:{sp}"]
    import jsonschema
    schema = json.loads(sp.read_text())
    v = jsonschema.Draft7Validator(schema)
    out = []
    for e in sorted(v.iter_errors(profile), key=lambda x: list(x.path)):
        loc = "/".join(str(p) for p in e.path) or "<root>"
        out.append(f"SCHEMA:{loc}:{e.message}")
    return out


def consistency_errors(profile: dict) -> list[str]:
    """Cross-axis consistency rules. Assumes schema-valid enums; guards defensively anyway."""
    errs: list[str] = []
    superlint = profile.get("superlint")
    compile_elab = profile.get("compile_elab")
    release_claim = profile.get("release_claim")

    if release_claim == "formal-lint" and superlint != "formal":
        errs.append("CONSISTENCY:release_claim=formal-lint requires superlint=formal "
                    f"(got superlint={superlint!r})")

    if release_claim == "structural-lint" and superlint not in ("structural", "formal"):
        errs.append("CONSISTENCY:release_claim=structural-lint requires superlint in "
                    f"{{structural,formal}} (got superlint={superlint!r})")

    # Any release claim rests on a clean integrated elaboration.
    if release_claim in ("compile-only", "structural-lint", "formal-lint"):
        if compile_elab != "required":
            errs.append(f"CONSISTENCY:release_claim={release_claim} requires compile_elab=required "
                        f"(got compile_elab={compile_elab!r}); a claim above syntax-style needs a "
                        "clean integrated-top elaboration as its base evidence")

    return errs


def validate_profile(profile: dict) -> dict:
    schema = schema_errors(profile)
    # Only run consistency checks when the schema is clean, to avoid noise on garbage input.
    consistency = consistency_errors(profile) if not schema else []
    reasons = schema + consistency
    return {"valid": not reasons, "reasons": reasons,
            "schema_errors": schema, "consistency_errors": consistency}


def main() -> int:
    ap = argparse.ArgumentParser(description="Validate an rtl_profile against schema + consistency.")
    ap.add_argument("profile", nargs="?", help="path to the profile JSON (or --json)")
    ap.add_argument("--json", default=None, help="inline profile JSON string")
    args = ap.parse_args()

    if args.json is not None:
        profile = json.loads(args.json)
    elif args.profile:
        profile = json.loads(Path(args.profile).read_text())
    else:
        ap.error("provide a profile path or --json")

    result = validate_profile(profile)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
