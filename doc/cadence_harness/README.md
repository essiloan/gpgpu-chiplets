# cadence_harness — Cadence-toolchain variant of the Babel AI-native Chiplet flow

A self-contained Claude Code harness that drives the **full digital IC back-end with Cadence EDA**
(Genus → Xcelium → Innovus → Conformal → JasperGold, with Innovus integrated timing/QRC/rail-analysis) on the **ASAP7 7nm
predictive PDK**. It mirrors the open-source [Babel](..) harness (same 5-agent pipeline, same
handoff/gate/hook/schema framework) — only the EDA engines change.

> 设计依据与详细调研分析见 [`cadence_harness_设计与调研分析.md`](./cadence_harness_设计与调研分析.md)。
> 使用指南见 [`cadence-harness-guide.md`](./cadence-harness-guide.md)。

## Why a Cadence variant?

The open-source Babel flow is fully functional but bounded by its tools. The Cadence variant:

1. **Collapses the PD backend 4→1.** Magic+QRouter+KLayout+Netgen become a single **Innovus** flow
   (with a real `ccopt` CTS engine the OSS flow lacked).
2. **Adds commercial-tool capabilities Babel lacked:** **Conformal LEC** (RTL↔netlist
   equivalence), **JasperGold** (formal CDC/RDC + SVA proof + lint), and **Innovus
   rail-analysis** for IR/current-density evidence at ASAP7's 0.7 V. Standalone Voltus is an
   upgrade path, not a verified current server capability.
3. **Unblocks synthesis.** The OSS box has a known yosys-abc crash that breaks combinational
   synthesis; Genus has no such issue and adds PLE + multi-V_T sizing.

## Pipeline

```
user ─► [bba-architect] ─ready-for-rtl─► [bba-guru-rtl] ─ready-for-verification─►
[bba-guru-verification] ─ready-for-synth─► [bba-guru-synthesis] ─ready-for-pd─►
[bba-guru-pd] ─signoff─► user
              ↑___________________ *-needs-fix 回流 ___________________|
```

| Agent | Engine(s) | Handoff out |
|-------|-----------|-------------|
| `/bba-architect` | (tool-agnostic spec) | `ready-for-rtl` |
| `/bba-guru-rtl` | JasperGold checklint / xrun -lint | `ready-for-verification` |
| `/bba-guru-verification` | Xcelium cov_work (+ JasperGold formal); IMC currently not found | `ready-for-synth` |
| `/bba-guru-synthesis` | Genus + Conformal LEC + JasperGold CDC + Innovus timing | `ready-for-pd` |
| `/bba-guru-pd` | Innovus P&R + QRC/timing/rail-analysis + Conformal + verify_drc | `signoff` |

## Quick start

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh          # Cadence + ASAP7 onto PATH; license comes from site env/private override
echo "$BB_CAD_PYTHON"                          # must be /home/s8/Babel/.venv/bin/python
claude                                          # active deployment: Cadence harness loads from ~/Babel/.claude
```

The previous open-source Babel harness is preserved at `~/Babel/.claude-opensourses`; this Cadence runtime is active at `~/Babel/.claude`.
```
> /bba-architect designs/my_ip         # → MAS + ready-for-rtl
> /bba-guru-rtl                        # → RTL + ready-for-verification
> /bba-guru-verification               # → 100% coverage + ready-for-synth
> /bba-guru-synthesis                  # → timing-closed netlist + ready-for-pd
> /bba-guru-pd                         # → GDSII + signoff
```

## What's identical to Babel (the framework)

- **5 agents** with the same roles, handoff labels (`ready-for-*`, `*-needs-fix`, `escalate-user`),
  convergence caps, write-scopes, and section-by-section agent contract.
- **Issue/handoff protocol** (`designs/<name>/.handoff/<label>.md` + `handoff_log.jsonl`).
- **Quality gates** — same `_gate_common/gate_runner.py` engine; same gate domains (rtl/test/synth/pd);
  same pass/fail → quality_gate_*.json → commit-block semantics.
- **7 hooks** — validate-bash-cmd (dangerous-pattern + recoverability ban), commit-quality-gate,
  change-propagate, pipeline-advance, validate-input-schema, write-arch-freeze-check, session-summarize.
- **7 JSON schemas** — same field names where tool-agnostic; the schema ↔ gate ↔ render coupling
  contract is preserved (three-place atomic update rule).
- **Spec-Code traceability** — REQ_ID propagation, `@requirement`/`@spec_hash`/`@verifies` tags.

## What changed (the engines)

| Role | Babel (open-source) | cadence_harness |
|------|---------------------|-----------------|
| Lint | verible | **JasperGold checklint** / xrun -lint |
| Sim | Verilator | **Xcelium (xrun)** |
| Coverage | verilator_coverage (LCOV) | Xcelium `cov_work/`; **IMC not found on current server** |
| CDC/RDC | pyverilog AST heuristic | **JasperGold CDC** (formal) |
| Synthesis | Yosys + ABC | **Genus** (PLE, multi-V_T) |
| STA | OpenSTA | **Innovus integrated timing** (standalone Tempus upgrade path) |
| Equivalence (LEC) | — | **Conformal LEC** *(new)* |
| Formal property | — | **JasperGold** *(new)* |
| Floorplan/Place/CTS/Route | Magic + QRouter | **Innovus** (one tool) |
| Extraction | Magic extract SPICE | **Quantus QRC via Innovus `extractRC`** → SPEF |
| Power / IR / current-density | — | **Innovus rail-analysis** *(new; standalone Voltus upgrade path)* |
| DRC | Magic / KLayout | **Innovus verify_drc** (+ Pegasus/Calibre optional) |
| Physical LVS / connectivity | Netgen | **Conformal LEC** + Innovus verifyConnectivity as a research-flow surrogate; not a foundry physical LVS deck |
| GDSII export | KLayout | **Innovus streamOut** |

## Layout

```text
/home/s8/Babel/
├── .claude/                         # active cadence_harness runtime/config root
│   ├── CLAUDE.md                    # project instructions
│   ├── settings.json                # env, permissions, hook wiring
│   ├── identity.json                # ECC-style project identity
│   ├── cadence-harness.json         # managed-surface manifest
│   ├── scripts/                     # cadence_env.sh + audit utilities
│   ├── agents/                      # bba-architect, bba-guru-{rtl,verification,synthesis,pd}
│   ├── commands/                    # /bba-* and /bb-* slash-command trampolines
│   ├── skills/                      # Cadence invoke skills + adapted/tool-agnostic skills + bb-gate
│   ├── hooks/                       # hooks + lib/common.sh
│   ├── schemas/                     # inter-stage JSON schemas
│   └── references/                  # tool versions, architecture, conventions, flow, ASAP7 assets/corners
├── .claude-opensourses/             # preserved open-source harness backup
└── doc/cadence_harness/             # human-facing Cadence harness docs
```

Policy: all active Cadence harness runtime/config assets live under `/home/s8/Babel/.claude`; all Python calls use `/home/s8/Babel/.venv/bin/python` via `$BB_CAD_PYTHON`; human-facing Cadence docs live under `/home/s8/Babel/doc/cadence_harness`. The Babel repository root remains the normal project workspace. Check the active deployment with `source .claude/scripts/cadence_env.sh && $BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-python --check-commands --check-pdk --check-native-sim`.

## Status & honest limitations

If Icarus Verilog or Verilator is used during validation/smoke checks, this harness resolves and reports the `s8` user-native entry paths under `/home/s8/.local/bin` (`iverilog`, `vvp`, `verilator`, `verilator_coverage`) via `cadence_env.sh` and `audit_harness_layout.py --check-native-sim`.


- **Verified installed on this box:** Genus 25.12, Xcelium 26.03, Innovus 25.12, Conformal LEC
  25.20, JasperGold 2026.03, Joules wrapper, Verisium/Indago, Sigrity PowerSI.
- **Verified current fallbacks:** QRC through Innovus `extractRC`; STA through Innovus integrated
  timing; IR/power/current-density evidence through Innovus rail-analysis.
- **Not installed / not on PATH:** Tempus, Voltus, Pegasus/Assura/Calibre, Quantus on PATH, IMC.
  Current fallback is Innovus in-design DRC/connectivity plus Conformal LEC for logical
  equivalence; this is not a foundry-qualified physical LVS/DRC signoff deck. Skills carry
  `--engine`/`--deck` switches for zero-code upgrade.
- **ASAP7 is predictive** — PPA numbers are relative only; not tape-out-grade.
