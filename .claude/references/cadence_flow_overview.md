# Cadence Digital Flow Overview — cadence_harness

The end-to-end Cadence toolchain the harness drives. Each box maps 1:1 to a `bb-invoke-*` skill.
This is the **pure-Cadence** mirror of Babel's open-source `Yosys→OpenSTA→Magic→QRouter→KLayout→Netgen` flow.

```
                         ┌───────────────────────────────────┐
                         │  RTL (SystemVerilog, file_list.f) │
                         └────────────────┬──────────────────┘
                                          │
            ┌─ bb-check-lint ────────────►│ JasperGold -checklint / xrun -lint
            │                             ▼
   前端综合  │                    ┌─────────────────┐
            └───────────────────► │  Genus (PLE)    │  RTL → gate netlist + SDF + QoR
                                  │  bb-invoke-genus│  (multi-V_T, ASAP7 NLDM)
                                  └────────┬────────┘
                                           │ netlist.v + SDC
            ┌──────────────────────────────┼──────────────────────────────┐
            │                              │                              │
   ┌────────▼─────────┐         ┌──────────▼──────────┐         ┌──────────▼──────────┐
   │ Xcelium (xrun)   │         │ Conformal LEC       │         │ JasperGold          │
   │ bb-invoke-xcelium│         │ bb-invoke-conformal │         │ bb-invoke-jaspergold│
   │ RTL+gate sim     │         │ RTL↔netlist equiv.  │         │ formal CDC/property │
   │ + IMC coverage   │         │ (sign-off LEC)      │         │ (CDC/RDC + SVA)     │
   └────────┬─────────┘         └──────────┬──────────┘         └──────────┬──────────┘
            │                              │                              │
            └──────────────────────────────┼──────────────────────────────┘
                                           │ verified gate netlist + SDC
                                  ┌────────▼────────────────────────────────┐
                                  │          Innovus (P&R, unified)         │
                                  │          bb-invoke-innovus              │
                                  │  init → floorplan → pdgen → place →     │
                                  │  cts(ccopt) → route(NanoRoute) → opt →  │
                                  │  extractRC(Quantus) → streamOut(GDS)    │
                                  └────────┬────────────────────────────────┘
                                           │ DEF + GDS + SPEF
                  ┌────────────────────────┼────────────────────────┐
                  │                        │                        │
         ┌────────▼────────┐    ┌──────────▼──────────┐   ┌──────────▼──────────┐
         │ Innovus timing  │    │ QRC via Innovus     │   │ Innovus rail        │
         │ bb-invoke-tempus│    │ bb-invoke-quantus   │   │ bb-invoke-voltus    │
         │ MMMC STA        │    │ extractRC → SPEF    │   │ IR/power/current    │
         └────────┬────────┘    └──────────┬──────────┘   └──────────┬──────────┘
                  │                        │                        │
                  └────────────────────────┼────────────────────────┘
                                           │ GDSII
                                  ┌────────▼────────────────────────────────┐
                                  │  In-flow PV / logical equivalence       │
                                  │  bb-invoke-physverify                   │
                                  │  primary: Innovus verify_drc +          │
                                  │           Conformal LEC (logic equiv.)  │
                                  │  optional: Pegasus / Calibre sign-off   │
                                  └─────────────────────────────────────────┘
                                           │
                                           ▼  GDSII signoff (→ user)
```

## Stage → skill → tool → artifact

| Stage | Skill | Cadence tool | Primary artifact | Report |
|-------|-------|--------------|------------------|--------|
| Lint | bb-check-lint | JasperGold `-checklint` | — | lint findings JSON |
| Sim | bb-invoke-xcelium | Xcelium `xrun` | `sim_results/*.vcd` | sim log + cov_work |
| Coverage | bb-collect-coverage | IMC | `coverage.json` | code/functional % |
| CDC/RDC | bb-check-cdc | JasperGold CDC | `cdc/cdc_report.json` | CDC violations |
| Formal | bb-invoke-jaspergold | JasperGold | `formal/proof_report.json` | proven/falsified |
| Synthesis | bb-invoke-genus | Genus | `synth/netlist.v` + `.sdf` | QoR (area/timing/power) |
| SDC | bb-create-sdc | Genus / Innovus timing validation | `constraints/*.sdc` | — |
| Floorplan | bb-create-floorplan | (renders Innovus TCL) | `pd/floorplan.tcl` | — |
| LEC | bb-invoke-conformal | Conformal LEC | `lec/lec_report.txt` | match/differ |
| P&R | bb-invoke-innovus | Innovus | `pd/<name>.enc`, `pd/routed.def`, `gdsii/*.gds` | timing/DRC/area |
| Extraction | bb-invoke-quantus | Quantus QRC via Innovus `extractRC` | `pd/<name>.spef` | RC summary |
| STA | bb-invoke-tempus | Innovus integrated timing (Tempus upgrade path) | `pd/timing_signoff.json` | WNS/TNS per corner |
| Power/IR/current-density | bb-invoke-voltus | Innovus rail-analysis (Voltus upgrade path) | `pd/power_report.json` | IR/power/current-density evidence |
| DRC / connectivity / LEC | bb-invoke-physverify + bb-invoke-conformal | Innovus verify_drc/verifyConnectivity + Conformal LEC | `pd/drc_report.txt`, `pd/lvs_report.txt`, `lec/*` | violations/connectivity/equivalence |

## Data format spine (standard formats between every box)

```
SystemVerilog ─► (Genus) ─► Verilog netlist ─► (Innovus) ─► DEF + SPEF + GDSII
                                  ▲                          │
                                  │                          ▼
                       SDC ────────┤              (Innovus timing/rail/QRC)
                                  │
                       SDF ◄── (Genus/Innovus) ──► gate-level sim (Xcelium)
```

Every tool exchanges **standard formats** (Verilog, LEF/DEF, Liberty, SPEF, SDF, GDSII, SDC) —
this is the same spine as the open-source flow; only the engines change.

## Where the Cadence flow differs structurally from the open-source flow

1. **PD backend collapses 4→1.** Magic+QRouter+KLayout+Netgen become **Innovus** (one binary,
   one `.enc` design database, one TCL flow). CTS gains a real engine (`ccopt`) the OSS flow
   never had.
2. **New commercial-tool capabilities.** Conformal LEC (equivalence), JasperGold (formal/CDC),
   and Innovus rail-analysis (IR/power/current-density evidence) are absent in the OSS harness.
   Standalone Voltus is an upgrade path, not a current server capability.
3. **MMMC is first-class.** Multi-corner timing is set up once in Innovus and checked through
   Innovus integrated timing; standalone Tempus remains a zero-code upgrade path.
4. **DRC/connectivity/LEC uses Cadence-native in-flow verification** (Innovus
   `verify_drc`/`verifyConnectivity` + Conformal LEC) because standalone Pegasus/Calibre are not
   installed. This is a research-flow surrogate, not a foundry physical LVS/DRC signoff deck; the
   skills carry a `--deck` switch so a Pegasus/Calibre license slots in without code change.
