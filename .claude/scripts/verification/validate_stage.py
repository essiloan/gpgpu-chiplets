#!/home/s8/Babel/.venv/bin/python
"""validate_stage.py — schema-validate one verif_<stage>_report.json (envelope allOf + stage).

bba-guru-verification refactor plan §9/§12.1/§18.2. Each Stage-1 worker writes an immutable
verif_<stage>_report.json that must satisfy verif_stage_envelope.schema.json (candidate identity,
provenance, evidence_grade, attempt, terminal status) PLUS its stage-specific schema. This is the
per-stage gate consumed by bb-hook-verif-stage-artifact-check.sh.

The harness validators use plain jsonschema.validate with NO $ref resolver, so — exactly like
assemble_synth_report.py --validate-stage — we splice the envelope schema inline wherever a stage
schema's allOf entry $refs verif_stage_envelope.schema.json. Fail-closed: any load/parse/validation
error returns valid=False with a typed message; nothing is ever assumed valid.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

_SCHEMA_DIR = Path(__file__).resolve().parents[2] / "schemas"
_ENVELOPE = "verif_stage_envelope.schema.json"

# artifact_type -> stage schema filename
_STAGE_SCHEMA = {
    "verif_contract_report": "verif_contract_report.schema.json",
    "verif_env_report": "verif_env_report.schema.json",
    "verif_test_package_report": "verif_test_package_report.schema.json",
    "verif_dynamic_report": "verif_dynamic_report.schema.json",
    "verif_formal_report": "verif_formal_report.schema.json",
    "verif_coverage_report": "verif_coverage_report.schema.json",
    "verif_release_report": "verif_release_report.schema.json",
}


def load_stage_schema(artifact_type: str) -> dict:
    """Load the stage schema and splice the envelope inline (no resolver in harness validators)."""
    fname = _STAGE_SCHEMA.get(artifact_type)
    if not fname:
        raise FileNotFoundError(f"no schema mapped for artifact_type={artifact_type!r}")
    spath = _SCHEMA_DIR / fname
    if not spath.is_file():
        raise FileNotFoundError(f"schema file missing: {spath}")
    schema = json.loads(spath.read_text())
    if "allOf" in schema:
        env = json.loads((_SCHEMA_DIR / _ENVELOPE).read_text())
        spliced = []
        for a in schema["allOf"]:
            if isinstance(a, dict) and str(a.get("$ref", "")).endswith(_ENVELOPE):
                spliced.append(env)
            else:
                spliced.append(a)
        schema["allOf"] = spliced
    return schema


def validate_stage_report(path: str | Path) -> dict:
    """Load + schema-validate one stage report. Returns {valid, artifact_type, stage?, error?}."""
    import jsonschema

    try:
        rec = json.loads(Path(path).read_text())
    except (OSError, json.JSONDecodeError) as e:
        return {"valid": False, "error": f"load/parse failed: {e}"}
    if not isinstance(rec, dict):
        return {"valid": False, "error": "top-level JSON is not an object"}
    atype = rec.get("artifact_type")
    if not atype:
        return {"valid": False, "error": "missing artifact_type"}
    try:
        schema = load_stage_schema(atype)
    except FileNotFoundError as e:
        return {"valid": False, "artifact_type": atype, "error": str(e)}
    try:
        jsonschema.validate(rec, schema)
    except jsonschema.ValidationError as e:
        return {"valid": False, "artifact_type": atype,
                "error": e.message, "path": list(e.absolute_path)}
    return {"valid": True, "artifact_type": atype, "stage": rec.get("stage")}


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Validate one verif_<stage>_report.json against envelope + stage schema.")
    ap.add_argument("--validate-stage", required=True,
                    help="path to the verif_<stage>_report.json to validate")
    args = ap.parse_args()
    r = validate_stage_report(args.validate_stage)
    print(json.dumps(r, indent=2, ensure_ascii=False))
    return 0 if r.get("valid") else 1


if __name__ == "__main__":
    raise SystemExit(main())
