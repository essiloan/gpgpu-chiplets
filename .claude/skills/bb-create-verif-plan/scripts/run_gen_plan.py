#!/home/s8/Babel/.venv/bin/python
"""Generate verification plan document and return JSON status."""
import sys
import json
from pathlib import Path

def _repo_root() -> Path:
    return Path(__file__).resolve().parents[4]

def _repo_path(value: str, field: str) -> Path:
    root = _repo_root().resolve()
    p = Path(value)
    resolved = p.resolve() if p.is_absolute() else (root / p).resolve()
    try:
        rel = resolved.relative_to(root)
    except ValueError as exc:
        raise ValueError(f"{field} escapes repo root: {value}") from exc
    if len(rel.parts) >= 2 and rel.parts[0] == "designs" and rel.parts[1] == "designs":
        raise ValueError(f"{field} uses forbidden nested design root: {value}")
    if field in {"output_dir", "output_path"} and (len(rel.parts) < 2 or rel.parts[0] != "designs"):
        raise ValueError(f"{field} must be under canonical designs/<name>/ root: {value}")
    return resolved

def generate_verif_plan(mas_spec_file: str, output_dir: str) -> dict:
    """Generate verification plan from MAS spec."""
    try:
        mas_path = _repo_path(mas_spec_file, "mas_spec_file")
        with open(mas_path, 'r') as f:
            mas_spec = json.load(f)

        sys.path.insert(0, str(Path(__file__).parent))
        from render_plan_py import render_verif_plan
        plan_md = render_verif_plan(mas_spec)

        output_path = _repo_path(output_dir, "output_dir")
        output_path.mkdir(parents=True, exist_ok=True)
        top_module = mas_spec.get('top_module', 'unknown')
        plan_file = output_path / f'{top_module}_verif_plan.md'
        with open(plan_file, 'w') as f:
            f.write(plan_md)

        from parse_plan import parse_verif_plan
        plan_data = parse_verif_plan(str(plan_file))

        return {'status': 'pass', 'top_module': top_module, 'plan_file': str(plan_file),
                'test_scenarios': plan_data['total_scenarios'],
                'coverage_goals': plan_data['total_coverage_goals']}
    except FileNotFoundError:
        return {'status': 'error', 'message': f'MAS spec not found: {mas_spec_file}'}
    except Exception as e:
        return {'status': 'error', 'message': str(e)}

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: run_gen_plan.py <mas_spec.json> <output_dir>", file=sys.stderr)
        sys.exit(1)
    result = generate_verif_plan(sys.argv[1], sys.argv[2])
    print(json.dumps(result, indent=2))
    sys.exit(0 if result.get("status") == "pass" else 1)
