#!/home/s8/Babel/.venv/bin/python
"""Diagnostic: validate a JSON file against a JSON Schema and print the first error."""
import json, sys, jsonschema

if len(sys.argv) != 3:
    print("usage: validate_json_schema.py <artifact.json> <schema.json>")
    sys.exit(2)

a = json.load(open(sys.argv[1]))
s = json.load(open(sys.argv[2]))
v = jsonschema.Draft7Validator(s)
errors = sorted(v.iter_errors(a), key=lambda e: list(e.absolute_path))
if not errors:
    print("PASS")
    sys.exit(0)
for i, e in enumerate(errors[:10]):
    print(f"--- error {i+1} ---")
    print(f"  path: {list(e.absolute_path)}")
    print(f"  message: {e.message}")
    print(f"  validator: {e.validator} = {e.validator_value!r}" if e.validator != 'required' else "  validator: required")
    if e.validator == 'required' and isinstance(e.instance, dict):
        print(f"  instance keys: {sorted(e.instance.keys())[:20]}")
    if e.validator == 'additionalProperties':
        print("  extra key(s) mentioned in message")
print(f"\nTotal errors: {len(errors)}")
sys.exit(1)
