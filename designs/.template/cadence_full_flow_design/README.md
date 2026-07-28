# Cadence Full-Flow Design Template

Copy this directory structure when creating a new design under `designs/<design>/`. Do not copy PDK collateral into the design directory; use `platforms/asap7/platform_manifest.json` and `.claude/scripts/cadence_env.sh` for platform binding.

Required stable reports when generated:

- `rtl_artifact.json`
- `test_report.json`
- `synth_report.json`
- `pd_report.json`

Each EDA execution should create `runs/<run_tag>_<stage>/manifest.json` plus `scripts/`, `log/`, `report/`, `data/`, and `work/`.
