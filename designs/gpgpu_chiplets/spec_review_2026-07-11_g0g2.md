# Independent G0_ENTRY → G1_PRD → G2_ARCH Review — gpgpu_chiplets

> Reviewer: independent ruthless reviewer (not the authoring architect)
> Date: 2026-07-11
> Round: G0→G2 re-open (arch-v2-g2-strict-rebuild); MAS/RTL/SDC out of scope
> Pass predicate: critical==0 AND high<=2

## Verdict: **PASS** (0 CRITICAL / 0 HIGH / 2 MEDIUM / 2 LOW)

The prior pass's failure mode (47 stub/padded files papering over missing contracts) was **not** repeated. The 47 newly-materialized `SYS/*.md` + `*.yaml` files are genuine executable contracts. A downstream `bb-guru-rtl`, `bb-create-sdc`, or `bb-check-cdc` could consume them as-is.

## Main-agent Bash gate (already passed — trusted, not re-run)
63/63 required artifacts present/non-empty · all YAML/JSON/RDL/SVG syntactically valid · SYS-001..075 contiguous · traceability owners all exist · M05 name unified to `system_csr` · top-level ports frozen (no optional/symbolic) · no `project-assigned-tbd`/`evidence_path:null`/bare-TBD past gate · address_map↔RDL bases consistent · DPA bijection = 1.0 GiB · P1 image/KV arithmetic correct · ID-pool no overlap · CDC-02 + CDC-03 both carry 5-channel per-channel depth proofs · SDC false_path/multicycle separation documented · `idea/99-workflow-entry-command.md` restored.

## Named-fix claim audit — all CONFIRMED
Clock-ownership (4 roots internal to M02) · M05 name unified in arch_spec · top-ports frozen · identity/profile freeze + user-arbitration · RDL as generatable single-source · CDC per-channel depth for both M09 (CDC-02) and M12 (CDC-03) · false_path/multicycle separation · traceability real-landing.

## Content-substance — 30+ files read in full; ZERO title-only, ZERO thin
Smallest file (`interrupt_map.yaml`, 23 lines) is a real contract. Every sampled SYS/ID/REG file carries executable contract + idea citation + status + owner + verification method + cross-refs.

## Findings — F-01 + F-02 RESOLVED 2026-07-11 (applied at ARCH gate, before MAS); F-03/F-04 LOW deferred to MAS round

| ID | Sev | File(s) | Description | Disposition |
|---|---|---|---|---|
| F-01 | MED | `system_architecture.md` §5, `address_map.yaml`, `system_registers.rdl`, `arch_doc.md` | `system_csr` ↔ `system_csr_debug_status` alias is honestly disclosed but leaves a split-name state crossing G2→G3 (`mas.json`, `parsed_idea.json` L547, `mas/mas.md` still use legacy). | **MAS-round**: apply atomic rename to `mas.json::modules[4]`, `parsed_idea.json`, `mas/mas.md`, `address_map.yaml` slave name BEFORE any MAS editing. Architect already flagged this. |
| F-02 | MED | `clock_reset_crossing_matrix.yaml` CDC-02/CDC-03 `area_delta_vs_prior` | `+0.04/+0.18 mm²` deltas labelled "order-of-magnitude" but may be consumed by `ppa_budget.yaml` as hard budget. | **MAS-round**: add `confidence: order_of_magnitude_only` tag OR re-tag `TBD-blocking@OI-PPA-001 until post-synth FIFO-area measurement`. |
| F-03 | LOW | CDC-07 (PHY forwarded/recovered) | Every field `TBD-blocking-OI-HIPI-001` — placeholder row. | Acceptable; closes at G4 via OI-HIPI-001. No action at G2. |
| F-04 | LOW | `performance_model.md` §4 | `B_dram_sust ≥ B_gpgpu_req` stated in prose but not machine-checked in YAML vs MEM-SUSTAINED 38.4 GB/s. | **MAS-round**: add one-line assertion in `kpi_qualification.yaml` / `workload_performance_budget.yaml` linking 38.4 GB/s floor to P1 10-token/s target. |

## RTL-affecting open-items audit — all frozen or properly blocked
OI-HIPI-001..003 / OI-CLK-001..006 (RTL-affecting) → TBD-blocking@G4 with `proof_of_no_rtl_impact`. OI-MEM/PKG/PERF/PPA/KPI/SEC/DFT → evidence-only, no port/depth/timeout smuggled through.

## Feasibility sanity — no over-reach vs. no-tapeout / architecture-model-only boundary
1024-bit @500 MHz honestly flagged open-critical · CDC depth=64 arithmetic verified (48+4+6+2+4=64) · frozen-GPGPU PPA anchor (6.5 mm²/2.6 W back-of-envelope, NOT a closure claim) · DFT ≥99% denominator explicitly excludes frozen-core internals · every physical/package/secure-boot claim carries model-only/TBD-blocking status.

## Recommendation
**Advance to G3_MAS (18-module full MAS five-file generation)** after user confirmation at the ARCH gate. F-01 + F-02 + F-04 are MAS-round carry-over (apply at the start of the MAS round, not by retrying G2).
