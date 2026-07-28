# Chiplet_Server Cadence Inventory — 2026-07-07

This note records the sanitized live probe used to refine `cadence_harness`.

## Probe Context

| Field | Value |
|-------|-------|
| SSH alias | `Chiplet_Server` |
| Hostname | `Practical_Training` |
| User | `s8` |
| Kernel | Linux 4.18.0-553.el8_10.x86_64 |
| Cadence root | `/data/eda_tools/z_cadence` |
| Date | 2026-07-07 |

License endpoints, token-like variables, and private provider environment values were deliberately
not recorded.

## Installed / Resolved Commands

| Command | Resolution / version evidence |
|---------|-------------------------------|
| `genus` | `/data/eda_tools/z_cadence/genus/25.12-s067_1/bin/genus`; version `25.12-s067_1` |
| `innovus` | `/data/eda_tools/z_cadence/bin/innovus`; wrapper required; version `25.12-s079_1` |
| `xrun` | `/data/eda_tools/z_cadence/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081/tools.lnx86/inca/bin/64bit/xrun`; version `26.03-a081` |
| `lec` | `/data/eda_tools/z_cadence/conformal/lec.25.20-s200/bin/lec`; version `25.20-s200` |
| `jaspergold` / `jg` | Jasper 2026.03 FCS under `/data/eda_tools/z_cadence/jq26/.../jasper_2026.03/bin` |
| `joules` | `/data/eda_tools/z_cadence/bin/joules`; wrapper launches Xcelium `xrun`, version output is `xrun(64) 26.03-a081` |
| `powersi` | Sigrity tree under `/data/eda_tools/z_cadence/sig25.1.2/SIGRITY20251/tools.lnx86/bin` |
| `indago` / `verisium_debug` | Verisium Debug 26.03.081-a |

## Missing / Not On PATH

| Command | Status |
|---------|--------|
| `tempus` | Not found |
| `voltus` | Not found |
| `quantus` | Not on PATH; direct binary found in Innovus tree but direct execution failed with missing `libzmq.so.5` |
| `pegasus` | Not found |
| `imc` | Not found on PATH and not found in shallow `/data/eda_tools/z_cadence` executable search |
| `virtuoso` / `spectre` | Not found on PATH in the sanitized probe |

## Innovus Rail-Analysis Help Facts

| Command | Live help result |
|---------|------------------|
| `analyze_rail` | `analyze_rail <name> -type {domain net} -output <dir>` |
| `set_rail_analysis_mode` | Supports `-method {static dynamic era_static era_dynamic}` and `-accuracy {xd hd}` |
| `set_rail_analysis_domain` | Supports `-name`, `-pwrnets`, `-gndnets` |
| `create_power_pads` | Supports `-net <net> -auto_fetch`; no `-auto` option |
| `report_power_rail_results` | Supports `-plot ir|jpeak|jrms|... -filename <file>` |
| `report_em` | No help / unsupported command |

## Harness Consequences

- Always invoke Innovus through `/data/eda_tools/z_cadence/bin/innovus`.
- Treat `bb-invoke-tempus --engine innovus` as the default STA path.
- Treat `bb-invoke-quantus` as QRC via Innovus `extractRC`; do not call direct `quantus`.
- Treat `bb-invoke-voltus` as Innovus rail-analysis on this server; standalone Voltus is an upgrade path.
- Treat `bb-collect-coverage` as fail-closed with `IMC_NOT_FOUND` until IMC is installed or added to PATH.
- Use `lec`, not `conformal`, for Conformal LEC.

## Harness Verification Performed

| Check | Result |
|-------|--------|
| Uploaded current `.claude/scripts/cadence_env.sh` to `/tmp/cadence_env_harness_test.sh` and sourced it on `Chiplet_Server` | Passed; resolved `genus`, `innovus`, `xrun`, `lec`, and `jg` |
| Claude Code runtime/provider environment preservation smoke test | Passed; source wrapper restored the pre-existing marker value |
| Local Python AST parse for `.claude/**/*.py` | Passed |
| Local JSON parse for schemas/settings | Passed |
| `_gate_common` regression tests | Passed |
| `bb-invoke-voltus` rail-analysis Tcl render smoke test | Passed; emitted `set_rail_analysis_domain`, `set_rail_analysis_mode`, `analyze_rail`, and `report_power_rail_results` |
| `bb-invoke-xcelium` optional IMC snapshot render smoke test | Passed; emitted `command -v imc` guard and `BB_IMC_SNAPSHOT_SKIPPED` marker |

## Retrieval Log

```yaml
retrieval_log:
  task: "Probe Chiplet_Server Cadence toolchain for cadence_harness refinement"
  date: "2026-07-07"
  local_context:
    - "cadence_harness/.claude/references/cadence_tool_versions.md"
    - "cadence_harness/.claude/scripts/cadence_env.sh"
    - "cadence_harness/.claude/skills/bb-invoke-*/scripts"
  remote_queries:
    - "ssh Chiplet_Server 'hostname; whoami; uname -a'"
    - "command -v genus innovus tempus voltus quantus xrun lec jaspergold jg joules imc pegasus"
    - "tool -version probes for genus/innovus/xrun/lec/jaspergold/jg/joules"
    - "find /data/eda_tools/z_cadence for focused executable names"
    - "Innovus help probes for analyze_rail/report_power/report_em/set_rail_analysis_mode/create_power_pads"
  sources_checked:
    - title: "Chiplet_Server live command probes"
      type: "measurement"
      status: "used"
      reason: "Authoritative for this harness deployment target"
    - title: "/data/eda_tools/z_cadence/env.sh"
      type: "site script"
      status: "used sanitized"
      reason: "Defines wrapper paths and tool homes; license/provider-sensitive lines not recorded"
  gaps:
    - "No full Cadence design run was executed."
    - "No license checkout stress test was performed."
    - "No IMC executable was found; coverage parsing remains blocked until installation/path update."
```
