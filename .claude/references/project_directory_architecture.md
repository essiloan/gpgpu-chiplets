# Babel Cadence Full-Flow Project Directory Architecture

Status: active  
Last updated: 2026-07-08  
Host: Chiplet_Server  
Project root: `/home/s8/Babel`  
Harness runtime root: `/home/s8/Babel/.claude`

## Purpose

This note fixes the project-side directory contract for Cadence-assisted digital IC full-flow work under Claude Code. It complements the harness runtime boundary: `.claude/` contains the agent/skill/hook/schema runtime, while `/home/s8/Babel/designs/<design>/` contains design data, EDA evidence, and handoff artifacts.

The structure is based on the project note `RTL_to_GDS_full_flow_project_directory_architecture.md`, which summarizes RTL-to-GDS teaching flows using staged scripts, separated design/platform configuration, and `data/log/report/work` run evidence. It is adapted here for the active Cadence toolchain: Genus, Xcelium, JasperGold, Conformal LEC, and Innovus on ASAP7.

## Top-Level Contract

```text
/home/s8/Babel/
├── .claude/                         # Claude Code Cadence harness runtime only
├── doc/cadence_harness/             # human-facing harness docs
├── platforms/
│   └── asap7/
│       ├── README.md
│       ├── platform_manifest.json
│       └── mmmc/
│           ├── corners.yaml
│           └── views.tcl
└── designs/
    ├── README.md
    ├── .template/cadence_full_flow_design/
    └── <design>/
```

Rules:

- Do not copy PDK collateral into `platforms/` or `designs/`. The authoritative PDK remains `/home/s8/PDK/asap7`.
- Do not put harness runtime/configuration files outside `.claude/`.
- Do not put design RTL, EDA logs, simulation outputs, Innovus databases, GDS, or stage reports under `.claude/`.
- All generated EDA evidence should be attributable to a `runs/<run_tag>_<stage>/manifest.json`.

## Platform Layer

`platforms/asap7/` records project-side binding to the server PDK. It is not a PDK mirror.

```text
platforms/asap7/
├── README.md
├── platform_manifest.json
└── mmmc/
    ├── corners.yaml
    └── views.tcl
```

`platform_manifest.json` records:

- PDK root: `/home/s8/PDK/asap7`.
- Standard-cell root: `/home/s8/PDK/asap7/asap7sc7p5t_28`.
- Tech LEF, cell LEF glob, Liberty globs, qrcTechFile, streamOut map, core site.
- Cadence tool role bindings.
- Corner policy: synthesis default `tt_0p77v_25c`; signoff set `ss_0p72v_100c`, `tt_0p77v_25c`, `ff_0p88v_m40c`.

## Design Layer

Each real design directory should follow this structure:

```text
designs/<design>/
├── idea/
├── PRD.md
├── arch_spec/
├── mas/
│   ├── fsm/
│   └── datapath/
├── rtl/
├── constraints/
├── verif/
├── tb/
├── sim_results/
├── coverage/
├── formal/
├── cdc/
├── synth/
├── lec/
├── pd/
├── sta/
├── power/
├── physverify/
├── gdsii/
├── reports/
├── .handoff/
├── .stale/
└── runs/
```

Stable handoff files, when produced, remain at the design root:

| File | Producer | Consumer | Schema |
|---|---|---|---|
| `rtl_artifact.json` | `bba-guru-rtl` | verification/synthesis | `.claude/schemas/rtl_artifact.schema.json` |
| `test_report.json` | `bba-guru-verification` | synthesis | `.claude/schemas/test_report.schema.json` |
| `synth_report.json` | `bba-guru-synthesis` | physical design | `.claude/schemas/synth_report.schema.json` |
| `pd_report.json` | `bba-guru-pd` | user signoff | `.claude/schemas/pd_report.schema.json` |

## Run Evidence Layer

Every EDA tool invocation should create a run evidence bundle:

```text
designs/<design>/runs/<YYYYMMDD_HHMMSS>_<stage>/
├── manifest.json
├── scripts/
├── log/
├── report/
├── data/
└── work/
```

Semantics:

- `manifest.json`: sanitized command, tool name/version/path, PDK manifest, input/output hashes, status, timestamps, exit code. It must not contain Cadence license endpoints or private tokens.
- `scripts/`: exact rendered Tcl/sh/do files used for this run.
- `log/`: raw tool logs such as `xrun.log`, `genus.log`, `innovus.log`, `lec.log`.
- `report/`: parsed and unparsed reports: QoR, timing, DRC, CDC, LEC, coverage, IR/EM.
- `data/`: tool outputs: netlist, SDF, DEF, SPEF, GDS, `.enc`, coverage DB snapshots when appropriate.
- `work/`: tool work/cache directories. This is not a stable handoff surface.

## Stage Mapping

| Claude stage | Stable directories | Run evidence examples |
|---|---|---|
| Architect | `idea/`, `PRD.md`, `arch_spec/`, `mas/` | `runs/*_arch/` for generated prompts/reviews if materialized |
| RTL | `rtl/`, `rtl_artifact.json` | `runs/*_lint/`, `runs/*_rtl_codegen/` |
| Verification | `verif/`, `tb/`, `sim_results/`, `coverage/`, `test_report.json` | `runs/*_xcelium/`, `runs/*_coverage/` |
| Formal / CDC | `formal/`, `cdc/` | `runs/*_jaspergold/`, `runs/*_cdc/` |
| SDC / Synthesis | `constraints/`, `synth/`, `synth_report.json` | `runs/*_genus/`, `runs/*_sdc/` |
| LEC | `lec/` | `runs/*_conformal/` |
| PD / P&R | `pd/`, `sta/`, `power/`, `physverify/`, `gdsii/`, `pd_report.json` | `runs/*_innovus/`, `runs/*_timing/`, `runs/*_rail/`, `runs/*_physverify/` |

## Maintenance Command

Create or repair the directory skeleton without deleting user files:

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --apply
```

Check only:

```bash
$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --check
```

Integrated full harness audit:

```bash
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py \
  --root . \
  --mode deployed \
  --check-python \
  --check-commands \
  --check-surface-integrity \
  --check-project-layout \
  --check-pdk \
  --check-native-sim
```

## Caveats

- Existing legacy design directories are allowed; the contract is additive. The maintenance script does not delete or move older layout.
- Stable reports may be absent for early-stage designs. The maintenance script reports these as warnings, not failures.
- Full signoff still requires real Cadence report evidence; directory existence alone is not signoff.
