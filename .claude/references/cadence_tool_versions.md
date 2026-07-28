# Cadence EDA Tool Versions — Single Source of Truth (cadence_harness)

This file is the **canonical version reference** for the cadence_harness toolchain — the
pure-Cadence counterpart of the open-source `Babel/.claude/references/tool_versions.md`.
Every `bb-invoke-*` skill's `scripts/run_*.py` version-pins against the strings below; if a
binary drifts, file a bug against THIS file, not the skill.

Last verified: 2026-07-07 (Beijing time) — probed live through `ssh Chiplet_Server`
on `Practical_Training` host. License endpoints and token-like environment variables were
intentionally not recorded.

## External role references

These sources establish each Cadence product's intended role in a digital RTL-to-GDS/signoff
flow. They do **not** override the live `Chiplet_Server` inventory below for binary availability,
version pins, wrapper requirements, or Tcl command signatures.

| Role | External source checked | Harness use |
|------|-------------------------|-------------|
| RTL synthesis | [Cadence Genus Synthesis Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html) | `bb-invoke-genus`, SDC lint primary |
| Physical implementation | [Cadence Innovus Implementation System](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html) | floorplan/place/CTS/route, integrated timing, QRC wrapper path, rail-analysis wrapper path |
| Digital simulation | [Cadence Xcelium Logic Simulator](https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html) | `xrun` RTL/gate simulation and `cov_work` generation |
| Signoff STA | [Cadence Tempus Timing Signoff Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html) | documented upgrade path; current server falls back to Innovus integrated timing |
| EM/IR/power signoff | [Cadence Voltus IC Power Integrity Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html) | documented upgrade path; current server uses Innovus rail-analysis evidence |
| Parasitic extraction | [Cadence Quantus Extraction Solution](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html) | QRC via Innovus `extractRC`; do not call direct install-tree `quantus` on this server |
| Equivalence checking | [Cadence Conformal Technologies](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/conformal-technologies.html) | Conformal LEC via `lec` |
| Formal / static verification | [Cadence Jasper Formal Verification Platform](https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html) | JasperGold lint/CDC/formal |
| Physical verification | [Cadence Pegasus Verification System](https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html) | documented foundry-deck physical signoff upgrade path; not installed on current server |
| Coverage analysis | [Cadence Xcelium Integrated Coverage training](https://www.cadence.com/en_US/home/training/all-courses/86225.html) and [vManager datasheet](https://www.cadence.com/en_US/home/resources/datasheets/vmanager-ds.html) | IMC/vManager are coverage-analysis context; current server has no `imc`, so coverage collection fails closed |

## Installed Cadence tools (this box)

| Tool | Version (live) | Binary | Version-check command |
|------|----------------|--------|----------------------|
| **Genus** | 25.12-s067_1 | `/data/eda_tools/z_cadence/genus/25.12-s067_1/bin/genus` | `genus -no_gui -version` |
| **Xcelium (xrun)** | 26.03-a081 | `/data/eda_tools/z_cadence/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081/tools.lnx86/inca/bin/64bit/xrun` | `xrun -version` |
| **Innovus** | 25.12-s079_1 | `/data/eda_tools/z_cadence/bin/innovus` | `innovus -version` |
| **NanoRoute** | 25.12-s079_1 | (bundled in Innovus) | `innovus -version` (NR line) |
| **JasperGold** | 2026.03 FCS | `/data/eda_tools/z_cadence/jq26/…/jaspergold` | `jaspergold -version` |
| **Conformal LEC** | 25.20-s200 | `/data/eda_tools/z_cadence/conformal/lec.25.20-s200/bin/lec` | `lec -version` |
| **Joules wrapper** | xrun 26.03-a081 backend | `/data/eda_tools/z_cadence/bin/joules` | `joules -version` prints `xrun(64) 26.03-a081`; treat as Joules-on-Xcelium wrapper, not standalone Voltus |
| **Verisium Debug / Indago** | 26.03.081-a | `/data/eda_tools/z_cadence/vdebug/…/indago/bin` | `indago -version` |
| **Sigrity PowerSI** | 25.1.2 tree | `/data/eda_tools/z_cadence/sig25.1.2/SIGRITY20251/tools.lnx86/bin/powersi` | `powersi -version` produced no concise version line in the sanitized probe |
| **Quantus (QRC)** | IQuantus/TQuantus 24.1.0-s365 bundled under Innovus | direct binary exists at `/data/eda_tools/z_cadence/innovus/lnx86/tools.lnx86/extraction/bin/64bit/quantus` but direct invocation failed with missing `libzmq.so.5`; use Innovus wrapper + `extractRC` | `innovus -version` and Innovus `extractRC` flow |
| **Innovus rail analysis** | Innovus 25.12 rail-analysis command set | via `/data/eda_tools/z_cadence/bin/innovus` | `help analyze_rail`, `help set_rail_analysis_mode`, `help report_power_rail_results` inside Innovus |

### ⚠️ Tools referenced in the flow but NOT installed standalone

| Tool | Status | Fallback used in this harness |
|------|--------|-------------------------------|
| **Tempus** (standalone sign-off STA) | NOT on PATH | Sign-off STA runs through **Innovus integrated timing** (`timeDesign`/`report_timing` + MMMC). `bb-invoke-tempus` wraps the Innovus timing sign-off flow and documents standalone Tempus as the upgrade path. |
| **Voltus** (standalone) | NOT on PATH | Current harness uses **Innovus rail-analysis commands** for power/IR evidence. Treat standalone Voltus EM sign-off as an upgrade path, not a current server capability. |
| **IMC** (standalone coverage GUI/CLI) | NOT on PATH and not found in shallow install-tree search | Xcelium can still generate coverage databases; `bb-collect-coverage` currently returns `IMC_NOT_FOUND` until IMC is installed or its path is added. |
| **Pegasus / Assura** (DRC/LVS) | NOT on PATH | In-flow DRC/connectivity via **Innovus `verify_drc`/`verifyConnectivity`**; logical equivalence via **Conformal LEC**. Pegasus/Calibre/foundry deck remains the optional external physical sign-off path. |
| **Calibre** (Mentor/Siemens) | NOT Cadence, NOT installed | See Pegasus note. ASAP7 ships a Calibre rule deck, but it is intentionally out of scope for a *pure-Cadence* harness. |
| **Virtuoso / Spectre** | NOT on PATH in the sanitized probe | Not used in the digital RTL→GDSII flow. |

## Innovus rail-analysis command facts (live help probe)

The current server does **not** expose `report_em`, and the standalone `voltus` command is not
on `PATH`. Innovus 25.12 does expose rail-analysis commands:

| Command | Live signature / status | Harness consequence |
|---------|-------------------------|---------------------|
| `analyze_rail` | `analyze_rail <name> -type {domain net} -output <dir>` | Do not emit `-type static|dynamic`, `-voltage`, or `-report_dir`; they do not match this host. |
| `set_rail_analysis_mode` | requires `-method {static dynamic era_static era_dynamic}` and `-accuracy {xd hd}` for the main form | `bb-invoke-voltus` must select static/dynamic through `set_rail_analysis_mode`, not through `analyze_rail -type`. |
| `set_rail_analysis_domain` | `-name <domain> [-pwrnets <nets>] [-gndnets <nets>]` | Renderer should create a named VDD/VSS domain before `analyze_rail -type domain`. |
| `create_power_pads` | supports `-net <net> -auto_fetch`; no `-auto` option | Renderer must not emit `create_power_pads -auto`. |
| `report_power_rail_results` | supports `-plot ir|jpeak|jrms|... -filename <file>` | Use it for IR/current-density evidence files. |
| `report_em` | no help / unknown command | Do not require a `report_em` file from the current Innovus path. |

> The harness is designed so that **every stage runs with tools that are actually on this box**.
> Standalone Tempus / Pegasus are documented as the documented commercial sign-off upgrade and
> the relevant skills carry a clear `--engine innovus|tempus` / `--deck innovus|pegasus|calibre`
> switch so no code change is needed when licenses arrive.

## Open-source → Cadence mapping (what each Babel tool became)

| Pipeline role | Babel (open-source) | cadence_harness (Cadence) |
|---------------|---------------------|---------------------------|
| Lint | verible-verilog-lint | **slang `--lint-only`** (license-free pre-pass; `bb-check-lint engine=slang` is the authoritative license-free gate) → JasperGold `-checklint` (primary) / `xrun -lint` |
| Functional sim | Verilator | **Xcelium (xrun)** |
| Coverage | `verilator_coverage` | Xcelium `cov_work/` generation; **IMC not found on current server** (`bb-collect-coverage` fail-closeds with `IMC_NOT_FOUND`) |
| CDC / RDC | pyverilog/verible AST heuristic | **JasperGold CDC** (formal) |
| Logic synthesis | Yosys (+ embedded ABC) | **Genus** (PLE, multi-V_T) |
| STA | OpenSTA | **Tempus** (via Innovus timing sign-off on this box) |
| LEC (equivalence) | — (none) | **Conformal LEC** *(new)* |
| Formal property | — (none) | **JasperGold** *(new)* |
| Floorplan / Place / CTS / Route | Magic + QRouter | **Innovus** (one tool, NanoRoute + ccopt) |
| Parasitic extraction | Magic `extract` SPICE | **Quantus (QRC)** via `extractRC` → SPEF |
| Power / IR / current-density evidence | — (none) | **Innovus rail-analysis** + `report_power`; standalone Voltus/Joules remain upgrade paths |
| DRC | Magic / KLayout DRC | **Innovus `verify_drc`** (+ Pegasus/Calibre optional) |
| Physical LVS / connectivity | Netgen (SPICE vs netlist) | **Conformal LEC** (RTL↔netlist) + Innovus `verifyConnectivity` as a research-flow surrogate; not foundry physical LVS |
| GDSII export | KLayout streamOut | **Innovus `streamOut`** |

> Net effect vs open-source Babel: the PD backend **collapses 4 tools (Magic/QRouter/KLayout/Netgen)
> into 1 (Innovus)**, and the flow gains important commercial-tool capabilities Babel lacked:
> Conformal LEC, JasperGold formal/CDC, Innovus integrated timing/QRC/rail analysis. Standalone
> Voltus/Pegasus/Tempus remain upgrade paths on this server, not verified current capabilities.

## Native open-source & quality tools installed on this box (license-free, harness-usable)

Beyond the Cadence tools above, several best-in-class open-source tools are installed locally and
wired into skills (verified 2026-07-08; full swap record in
`doc/cadence_harness/tool_upgrade_record_2026-07-08.md`). They are not Cadence, so they are tracked
here rather than in the version-pinned Cadence table above.

| Tool | Version | Function in this harness |
|------|---------|--------------------------|
| **slang** | 11.0.0 | SystemVerilog lint pre-pass (`--lint-only`, compiler-grade, ms, no license). `bb-check-lint engine=slang` runs it as the authoritative license-free gate; `engine=auto` runs it as an advisory pre-pass before JasperGold `-checklint` / `xrun -lint`. Note: `slang --lint-only` returns rc=0 even on errors → gating is by parsed-error count, not rc. |
| **ripgrep (rg)** | 15.1 | Fast keyword search; primary engine for `bb-search-cbb` / `bb-search-protocol` (`rg -i -F -c` per-file scoring, Python `rglob` fallback). |
| **ruff** | 0.15 | Harness self-lint, rule set `F,E9` (pyflakes: unused imports/vars, undefined names, syntax/runtime). Via `.claude/scripts/lint_harness.py`. |
| **shellcheck** | 0.11 | Harness self-lint of `hooks/*.sh` + `lib/common.sh` (`-x` to follow sourced libs). Via `.claude/scripts/lint_harness.py`. |
| **verilator** | 5.050 | OSS sim + coverage engine (`/home/s8/.local/bin`). Wired into `bb-invoke-verilator` as the **IMC-free alternative to xcelium+IMC**: compiles SV→C++, sims with a C++ TB, and emits real line/branch/toggle/expr/fsm coverage (via `verilator_coverage`) with no IMC, no Xcelium license, no UCIS parser. |
| **verilator_coverage** | 5.050 | Parses Verilator `coverage.dat` → text summary (`line/toggle/branch/expr/fsm : NN%`). Consumed by `bb-invoke-verilator/parse_verilator.py` to fill `test_report.code_coverage`. |
| **cocotb** | 2.0.1 | Installed historically, but retired for this harness policy. Do not select it for new verification work; use Verilator plus C++ for the IMC-free path. |
| **gtkwave** | — | Waveform viewer (offline). |
| **svlint** | 0.9.5 | Backup SV linter; slang is the primary license-free path. |

Also installed (dev convenience, not yet wired into a skill): `fd`, `jq`, `bat`, `delta`, `yq`,
`shfmt`, `pyright`, `black`, `mypy`, `pre-commit`, `clang-format`, `markdownlint`, `yamllint`.

> These tools make several flows usable **without a Cadence license** (slang lint, rg knowledge
> search, ruff/shellcheck harness self-lint). When license pressure is high, prefer the slang path
> for SV lint and the ruff/shellcheck path for harness hygiene.

## Environment setup

All cadence_harness EDA invocations must source the Cadence environment first:

```bash
source .claude/scripts/cadence_env.sh                   # override: BB_CAD_ENV
```

`cadence_env.sh` sources the site Cadence environment when present, preserves Claude Code
`ANTHROPIC_*` / `CLAUDE_CODE_*` variables, prepends verified wrapper/tool paths, and exports
`ASAP7_ROOT` / `SC7P5T_28` (see `asap7_cadence_assets.md`). It does not hard-code license
endpoints; use a private local `BB_CAD_LIC_FILE` override if the site shell does not provide one.
The variable `BB_CAD_ENV` overrides the script path.

## Drift detection (CI recommendation)

```bash
# Verify every Cadence invoke skill agrees with this file's version strings
for f in .claude/skills/bb-invoke-*/SKILL.md; do
  grep -E 'Genus|Xcelium|Innovus|Tempus|JasperGold|Conformal|Voltus|Quantus' "$f"
done
```

## Update procedure

When upgrading / installing a tool:
1. Install / license it under `/data/eda_tools/z_cadence/...`.
2. Update this file (version + binary path).
3. Update the matching `bb-invoke-*/SKILL.md` version-check string.
4. Update `.claude/CLAUDE.md` EDA Toolchain table.
5. Run the drift-detection snippet above.
