# Product Requirements Document — gpgpu_chiplets

## A. Header / Metadata

| Field | Value |
|-------|-------|
| Profile | gpgpu-chiplets-smollm2-360m-w8-fp32-mem1g4h-v3 |
| idea_set_id | idea-42049ec8aba6a9b090f9d210 |
| flow_id | ARCH-gpgpu_chiplets-1784103017 |
| PRD version | v3.0 (regenerated from idea authority) |
| Date | 2026-07-15 |
| Status | candidate |

### Scope Summary

External-hosted single-logic-die HIPI-attached AI inference accelerator chiplet targeting ASAP7 7nm predictive PDK with Cadence flow. Deliverable: no-tapeout synthesis + P&R + DRC/LVS + GDSII + timing/area/power reports.

- **Workload**: batch-1 device-local forward-only autoregressive LLM inference
- **Topology**: 1 ASAP7 logic die + 1 MEM1G_4H 3D DRAM stack (1+4 dies, 1 GiB)
- **Transport**: HIPI-only D2D (GB/T 46280.1-.5-2025 series, AXI profile)
- **Compute**: Frozen Ventus GPGPU 2-SM raw RTL reuse (285 modules)
- **Frequency**: 4 x 500 MHz independent functional domains (CLKPLAN_F0_500)

### Non-Goals

1. Training/fine-tuning/backward/optimizer
2. Multi-request serving/dynamic batching/preemption
3. Second GPGPU/NPU die or independent compute chiplet
4. Independent SRAM/cache chiplet
5. On-chip host CPU
6. Full IOMMU/PASID/SVM or hardware coherency
7. PCIe/CXL/UCIe/BoW/AIB/CHI C2C
8. Runtime DVFS or live clock switching
9. Real DRAM array/TSV PHY (behavioral model only)
10. Product-level secure boot crypto or RoT
11. Real package/tapeout signoff
12. UPF power-off/retention/isolation

### Frozen Boundaries

| Boundary | Status | Constraint |
|----------|--------|------------|
| GPGPU RTL | read-only frozen | 285 modules, 2 SM, no manual SV edit |
| DRAM RTL | project-owned refactor | Preserve 1 GiB/4 dies/64 banks/1024-bit/ECC |
| Topology | frozen | 1 logic die + 1 memory stack |
| Frequency | frozen CLKPLAN_F0_500 | No runtime selector |
| HIPI | frozen protocol-only | No fallback D2D |
| Security lifecycle | frozen 3-state | TEST/DEV/LOCKED |
| Address map | frozen ADDRMAP_V1 | 64-bit PA; DRAM at 0; 5x4 KiB CSR pages |

---

## B. Requirements Table (SYS-001 through SYS-081)

### SYS-001 through SYS-010

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-001 | The system shall define exactly one `clk_sys` fixed-function local system controller for reset qualification/sequencing, HIPI profile/U0 and software-compatibility gates, DRAM init/validity, Ventus release, static-firewall enable, event aggregation and recovery. It shall have no instruction fetch/program memory, shall not be a generic AXI memory master, and shall not be represented as a host CPU, firmware processor or RoT. | idea/07 §Architecture requirements | Prevents hidden firmware attack surface; ensures deterministic boot/recovery | system_architect | Architecture/port inspection; boot/state/action sequence, no-hidden-master and capability-negative tests | ARCH | active | unchanged |
| SYS-002 | The system shall define a debug/security policy block for modeled lifecycle, debug lock, auth-result, alert and fault reporting; it shall not be described as a RoT or cryptographic trust anchor. | idea/07 §Architecture requirements | Separates security policy model from product crypto claims | security_owner | Security architecture review; lifecycle/auth-result transition tests; capability-claim scan | ARCH | active | unchanged |
| SYS-003 | Data, management, security and debug traffic shall use separate project queues or equivalent non-blocking paths; `TC_CTRL/TC_WR/TC_RD/TC_RAS` shall not be described as GB/T 46280 CN/VC encodings. | idea/07 §Architecture requirements | Guarantees management/recovery progress under data saturation | interconnect_owner | Formal deadlock check; saturation simulation; naming/profile audit | ARCH | active | unchanged |
| SYS-004 | The selected HIPI link-local sideband profile shall support presence, physical/data-link profile compatibility, training, fault and recovery events before high-speed data-lane training completes. Software-visible CSR/MMIO shall use the in-band AXI Packet path after U0 management service is available and shall not be assumed to traverse sideband. | idea/07 §Architecture requirements | Enables pre-data-lane fault recovery and two-stage compatibility | d2d_architect | Link-local bring-up and training-fail tests; sideband/in-band access-boundary assertions | ARCH | active | unchanged |
| SYS-005 | Every HIPI transaction crossing the package boundary shall carry or be mapped to requester ID, ordering domain, QoS class and security attribute. | idea/07 §Architecture requirements | Preserves end-to-end transaction provenance across D2D | d2d_architect | Protocol adapter assertion; scoreboard | ARCH | active | unchanged |
| SYS-006 | The baseline release shall implement software-managed non-coherent GPGPU accelerator memory semantics. | idea/07 §Architecture requirements | Matches workload (single device, no shared memory) and avoids coherency complexity | system_architect | Architecture gate; software ABI review | ARCH | active | unchanged |
| SYS-007 | In non-coherent mode, host/device buffer ownership, cache maintenance and fence rules shall be specified for software. | idea/07 §Architecture requirements | Prevents stale data hazards in non-coherent model | host_abi_owner | Driver tests; ownership/fence litmus tests | ARCH | active | unchanged |
| SYS-008 | `ADDRMAP_V1` shall use 64-bit byte-addressed half-open ranges: DRAM `[0x0,0x4000_0000)`, five 4-KiB control pages `[0x4000_0000,0x4000_5000)`, and default-deny `[0x4000_5000,2^64)`. `address_map.yaml` shall solely own global base/size/page-owner/policy while SystemRDL solely owns page-relative register layout. Full 64-bit decode shall precede subdecode; baseline shall not imply IOVA translation. | idea/07 §Architecture requirements | Single-authority address map prevents alias/overlap; 65-bit arithmetic prevents wrap | interconnect_owner | Generated RTL/header/RAL/doc combined-map consistency; exhaustive page/prefix/high-bit/last-byte alias and overlap scan | ARCH | active | changed |
| SYS-009 | Every host-visible memory path shall pass through a reset-default-deny static address firewall; only fixed baseline apertures may be opened after compatibility and policy checks. | idea/07 §Architecture requirements | Defense-in-depth; prevents unauthorized DRAM access before boot completion | control_security_owner | Negative aperture/boundary tests; security review | ARCH | active | unchanged |
| SYS-010 | The memory contract shall enumerate data/check protection, ECC decode/correction, valid initialization, partial-write RMW, scrub and optional repair-profile capabilities. Controller-local protected state shall own the first-fault record and export a coherent snapshot to `clk_sys`; the diagnostic buffer shall not be the sole authority. | idea/07 §Architecture requirements | Ensures memory subsystem correctness and fault observability | memory_architect | Capability-to-implementation audit; init/ECC/RMW/fault injection; reset/snapshot/status-log validation | ARCH | active | changed |

### SYS-011 through SYS-020

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-011 | D2D link shall expose selected lane status, CRC error count, ARQ request/negotiation/replay/retrain counters, replay-buffer high-water mark, training state and degrade state. Because baseline disables HIPI ECC10/FEC, no HIPI ECC correction capability or counter may be advertised; memory ECC remains a separate subsystem capability. | idea/07 | Enables link health monitoring; prevents false ECC capability claims | d2d_architect | CRC/TYPE/ARQ fault injection; capability-to-counter audit; CSR/status tests | VERIF | active | unchanged |
| SYS-012 | Data-plane saturation shall not block management/security recovery messages; proof shall cover project queue reservation, PAIF backpressure and any implementation-profile credit. | idea/07 | Guarantees recovery path availability under worst-case traffic | interconnect_owner | Stress tests; queue/flow-control proof | VERIF | active | unchanged |
| SYS-013 | Debug unlock shall be lifecycle-gated and require an explicit auth-result in non-test states; baseline policy shall not claim real credential or cryptographic authentication. | idea/07 | Prevents unauthorized debug access while maintaining honesty about capability | control_security_owner | Lifecycle/auth-result tests; negative claim audit | ARCH | active | unchanged |
| SYS-014 | The system test architecture shall cover pre-stack die test, partial-stack, full-stack pre-package, post-package and board-level access for the logic die, base/interface die and four DRAM data dies. | idea/07 | Six-die assembly requires stage-specific test access | dft_owner | Per-stage topology/reachability simulation; present/missing-die negative tests; supplier-collateral and result audit | ARCH | active | unchanged |
| SYS-015 | Every reset domain shall define requester-capability-aware outstanding handling. AXI has no protocol timeout: an accepted well-formed write may return `SLVERR` only after all expected W beats/WLAST, and a read error shall still return `ARLEN+1` beats/RLAST; otherwise the interface shall isolate/fail-stop and use coordinated reset. | idea/07 | Prevents protocol violations during reset/error; frozen GPGPU has no poison bit | interconnect_owner | Reset/error injection in every AW/W/B/AR/R phase; no-early-B/no-short-R/no-fabricated-success-D assertions; stale-epoch tests | VERIF | active | unchanged |
| SYS-016 | Thermal throttle and critical-condition containment shall have host-visible management status and a bounded hardware request/event path. The baseline has one logic supply domain and no PMIC/power switch; it shall stop allocation, throttle, drain/fail-stop and request external-platform action without advertising on-die emergency shutdown. | idea/07 | Honest thermal claim: request/event only, no on-die power-cut capability | system_architect | Thermal/fault model simulation; containment latency/request-ack tests; PMIC/power-cut negative capability audit | ARCH | active | unchanged |
| SYS-017 | Performance counters shall attribute bandwidth and latency to requester IDs. | idea/07 | Per-requester observability for performance debug and optimization evidence | performance_owner | Microbenchmark validation | VERIF | active | unchanged |
| SYS-018 | The baseline host/runtime ABI shall define one versioned launch descriptor, one doorbell, one completion/first-fault record, polling-first operation and an optional single level IRQ; queue rings and MSI/MSI-X are deferred. Frozen ports `kernel_asid/asid/gds_baseaddr/gds_size_total` shall be driven zero and shall not be writable ABI fields until a new verified use path is accepted. | idea/07 | Minimal ABI matches single-launch workload; prevents dead-port confusion | host_abi_owner | Host smoke tests; ABI/port-use compatibility tests; fixed-zero/nonzero-reject and banned-feature scan | ARCH | active | changed |
| SYS-019 | The fixed-function controller shall consume elaborated immutable policy constants, generated schema/profile/build identifiers or digest, and an explicit modeled auth-result input; baseline verification may inject mismatch/auth outcomes but shall not claim an authenticated loader, anti-rollback storage, signature verification or cryptographic secure boot. | idea/07 | Honest security model: consumes policy, does not create crypto assurance | control_security_owner | Generated-manifest consistency checks; schema/profile/build mismatch and auth-result fault injection; banned-loader/anti-rollback/crypto-claim audit | ARCH | active | unchanged |
| SYS-020 | Architecture shall instantiate exactly one ASAP7 logic die containing one frozen GPGPU subsystem and shall not create a separate `Compute Chiplet 0`, NPU, second compute subsystem, peer compute path or independent SRAM/cache chiplet. | idea/07 | Single-compute topology constraint; prevents scope creep | system_architect | Topology inspection; MAS/module-list review | ARCH | active | unchanged |

### SYS-021 through SYS-030

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-021 | Ventus Chisel source and server-side `parameters.scala` shall be regeneration authority; `rtl/gpgpu` shall be its manifest-bound integration projection. Current profile v3 shall preserve the reviewed 285-module, 2-SM, 1-cluster/L2, 8-warp-slot/SM and 32-lane/SM topology and raw ports. | idea/07 | Prevents source/output drift; establishes single regeneration authority | rtl_release_owner | Scala compile/profile assertions; generated filelist/hash/hierarchy/port/behavior diff; forbidden manual-edit scan | RTL | active | changed |
| SYS-022 | The logic die shall use a 1024-bit/64-bit-address/8-bit-ID AXI4 `2M x 1S` data fabric for GPGPU/HIPI-bulk to DRAM and an independent 32-bit/64-bit-address/no-ID AXI4-Lite `1M x 2S` control fabric for authorized HIPI or TEST/authorized-DEV `SYSDBG_ACCESS` to GPGPU command CSR and system CSR. | idea/07 | Separates bulk data from control; prevents DRAM saturation blocking management | interconnect_owner | MAS/interface/attribute review; width/connectivity lint; LOCKED-zero-request/SAFE_STATUS separation; legal/illegal shape and protocol assertions | ARCH | active | changed |
| SYS-023 | The external host shall access the accelerator only through HIPI; no PCIe, UCIe, CXL or on-chip host CPU shall be instantiated. | idea/07 | Single transport eliminates protocol interop complexity | system_architect | Top-level IO inspection; module-list review | ARCH | active | unchanged |
| SYS-024 | The memory subsystem shall model exactly one 1 GiB 3D DRAM stack composed of one base/interface die plus four 256 MiB data dies above the ASAP7 logic die, reached through a project-defined logical command/write-data/write-check/read-data/read-check/status boundary. | idea/07 | Fixed capacity matches P1 W8 image + KV + workspace; 3D stack avoids board-level memory | memory_architect | Stack/geometry/interface contract review; naming/compliance review; address, data/check and capacity tests | ARCH | active | unchanged |
| SYS-025 | The physical implementation target shall be ASAP7 and no-tapeout. `CLKPLAN_F0_500` shall be the sole authoritative functional plan; 1 GHz and 2 GHz plans shall remain evaluated-not-selected. | idea/07 | Anchors all PPA/timing to one clock plan; prevents build proliferation | physical_design_owner | Clock-profile schema; flow/SDC/MMMC review; selected-plan timing/report and rejected-option status checks | SYNTH | active | unchanged |
| SYS-026 | The workload shall use P0 stories15M FP32 as functional golden and P1 SmolLM2-360M-Instruct W8-storage/FP32-execute as the only architecture target; every performance and quality target remains `target-not-demonstrated` until its metric profile and reproducible evidence are complete. | idea/07 | Prevents premature performance claims; mandates evidence-gated promotion | workload_architect | Workload/profile schema; performance model; simulation benchmark; numerical validation report | VERIF | active | unchanged |
| SYS-027 | The GPGPU subsystem wrapper shall maintain an exact current `GPU.io_host_req` port-use manifest, atomically translate only the 15 consumed/configurable fields from one versioned AXI4-Lite descriptor, drive unused ports zero, and correlate the WG-ID-only `io_host_rsp` with the active launch sequence. | idea/07 | Prevents dead-port activation; ensures completion integrity | gpgpu_wrapper_owner | SV-use-path-to-CSR manifest; field packing/fixed-zero/WG-ID assertions; snapshot/counter saturation validation; unsupported-capability scan | RTL | active | changed |
| SYS-028 | The GPGPU memory adapter shall translate current 1024-bit raw A/D traffic into AXI4 while preserving source/ID, byte-address semantics, 128-bit mask and request backpressure. AXI error shall trigger wrapper first-fault/fail-stop/reset rather than a fabricated successful D response. | idea/07 | System correctness depends on adapter faithfulness; frozen raw D has no error bit | gpgpu_wrapper_owner | Raw-interface truth-table regression; AXI handshake/size/address/mask/source assertions; error/reset-with-outstanding tests; scoreboard | RTL | active | changed |
| SYS-029 | `rtl/dram` shall be treated as a project-owned, fully modifiable RTL/behavioral blackbox architecture; old `DRAM_AXI_VIP` parameters and the two-bank wrapper are migration inputs, not frozen authority. | idea/07 | Frees memory subsystem from legacy VIP constraints | memory_architect | Permission/path policy review; architecture revision check; model regression | ARCH | active | unchanged |
| SYS-030 | The DRAM blackbox shall implement 4 data layers, 2 bank groups/layer and 8 banks/group, for 16 banks/layer and 64 banks total. Each aligned 128-byte beat shall select one layer/group gang and stripe eight 128-bit/16-byte contributions across its eight banks. | idea/07 | Defines deterministic address-to-bank mapping for verification and performance modeling | memory_architect | Elaboration/config checks; exhaustive aligned-line plus byte-lane layer/group/bank/column/row bijection and gang-striping tests | RTL | active | unchanged |

### SYS-031 through SYS-040

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-031 | Current profile v3 GPGPU topology/ports/microarchitecture shall remain frozen, while profile metadata and validation in `parameters.scala` may be corrected under SYS-021/SYS-070. DRAM blackbox modules, parameters, timing, capacity organization, RAS and DFT behavior may be modified only while preserving SYS-024/SYS-030 and the model-only claim boundary. | idea/07 | Bounds modification authority for both frozen and modifiable IP | rtl_release_owner | Source/parameter/generated-RTL provenance and structural diff; DRAM schema and claim audit | ARCH | active | unchanged |
| SYS-032 | The 32-bit frozen GPU raw byte address shall not be called a 32-bit DPA. External memory acceptance shall require `GPU_addr[31:30]==0`, allowlisted raw opcode/size/mask, 128-byte alignment and whole-line containment. The AXI PA shall be `{34'b0,GPU_addr[29:0]}` because `DRAM_SYS_BASE=0`. | idea/07 | Prevents address aliasing between GPU local space and system PA | gpgpu_wrapper_owner | RTL path proof; high-bit/LDS-leak/line-boundary/no-wrap negative tests; adapter address assertion | RTL | active | changed |
| SYS-033 | The baseline shall use a minimal host command ABI with one launch descriptor, one completion/fault path and polling-first operation; multi-queue, preemption and complex hardware scheduling shall not be implemented. | idea/07 | Complexity ceiling matches batch-1 workload | host_abi_owner | CSR/ABI review; host command smoke tests | ARCH | active | unchanged |
| SYS-034 | The baseline shall freeze one HIPI-only, AXI-only functional profile and use project `TC_CTRL/TC_WR/TC_RD/TC_RAS` classes for scheduling without redefining standard CN/VC; dynamic protocol/profile selection shall not be implemented. | idea/07 | Prevents standard/project namespace confusion | d2d_architect | HIPI standard/profile review; class-to-CN mapping; saturation tests | ARCH | active | unchanged |
| SYS-035 | Deferred features may be promoted only when trace, benchmark, timing, area, power or verification evidence shows the minimal architecture cannot meet the target. | idea/07 | Evidence-gated optimization prevents premature complexity | system_architect | Phase gate review; evidence log | ARCH | active | unchanged |
| SYS-036 | Compatibility shall use two fail-closed stages: link-local sideband shall validate the selected physical/data-link profile before training/U0 service, then only the allowlisted identity page and safe status subset shall validate chiplet identity, architecture/profile, ABI/register-map, capability bits and build ID before launch page or DRAM bulk aperture opens. | idea/07 | Two-stage fail-closed prevents incompatible operation | system_architect | Link/software-profile mismatch matrices; pre-U0 and per-page CSR denial; generated-CSR consistency check | VERIF | active | unchanged |
| SYS-037 | Security lifecycle state, system activity state and HIPI link state shall be represented separately. System activity shall have exactly `RESET/EARLY_MGMT/INITIALIZING/OPERATIONAL/DEGRADED/RECOVERY`. | idea/07 | Prevents state conflation that causes incorrect access control | control_security_owner | State encoding/orphan-state scan; per-state/page access and transition assertions; reset/degrade/recovery tests | ARCH | active | unchanged |
| SYS-038 | The architecture shall define cold boot, model provisioning, launch, execution, completion/readback and recovery as end-to-end scenarios with preconditions, timeout, rollback and postconditions. | idea/07 | Ensures cross-module scenario completeness | system_architect | Scenario-to-test traceability; end-to-end directed regression | VERIF | active | unchanged |
| SYS-039 | Security claims shall be backed by an asset/threat/trust-boundary model and a protect/detect/recover fixed-function control-resilience contract. The controller shall consume immutable/generated policy rather than load or execute a firmware image. | idea/07 | Ties security claims to actual implementation capability | control_security_owner | Threat-model review; policy/profile/version/build-digest and modeled-auth fault injection; no-program-memory/no-loader hierarchy scan; claim-to-implementation audit | ARCH | active | unchanged |
| SYS-040 | The 3D stack shall have one machine-readable package contract covering stack order, coordinate system, die outline, bump/TSV classes, keepouts, timing, SI/PI, thermal, mechanical assumptions and analysis status. | idea/07 | Enables cross-discipline consistency checking | package_architect | Schema validation; RTL/SVG/package-net consistency; explicit no-signoff checks for absent evidence | ARCH | active | unchanged |

### SYS-041 through SYS-050

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-041 | Every asynchronous clock/reset boundary shall appear in a CDC/RDC matrix with payload class, crossing primitive, depth/stability contract, reset relation, reset epoch, fixed clock profile and verification owner. | idea/07 | Prevents metastability and data loss at domain boundaries | clock_reset_owner | Selected-profile CDC/RDC static analysis; waiver audit; reset-sequence and data-coherency assertions; capability scan | VERIF | active | unchanged |
| SYS-042 | TTFT, ITL, decode TPS and end-to-end latency shall use fixed timing boundaries and workload/build metadata; performance closure shall include distribution statistics and a trace-derived compute/memory/control budget. | idea/07 | Prevents non-comparable KPI measurements | performance_owner | Benchmark schema check; counter/trace reconciliation; reproducibility rerun | VERIF | active | unchanged |
| SYS-043 | Package TAP/boundary scan, project system debug, embedded-instrument access, embedded-core test, logic scan/OCC/ATPG, per-instance memory test, multidie/interconnect test and HIPI physical/link test shall have distinct owners, lifecycle rules and maturity claims. | idea/07 | Prevents DFT claim inflation from port/architecture-readiness | dft_owner | Layer/owner/claim matrix; collateral/report presence and maturity checks; test-mode simulation; prohibited-claim scan | ARCH | active | unchanged |
| SYS-044 | Every normative SYS requirement shall map to an owning artifact, implementation object, verification test/assertion/report, maturity state and open evidence gap. | idea/07 | Enables traceability and orphan detection | system_architect | `requirement_traceability.yaml` schema and orphan check | ARCH | active | unchanged |
| SYS-045 | The project planning ceiling shall remain `80 mm² / 20 W`, and the implementation planning target shall remain `<=72 mm² / <=18 W` with a nominal 10% budget reserve. No closure claim is allowed without hierarchical synthesis/P&R/power reports under named corner, voltage, temperature and activity assumptions. | idea/07 | Prevents premature PPA closure claims | physical_design_owner | KPI/provenance schema; Genus/Innovus area reconciliation; power methodology/report review | SYNTH | active | unchanged |
| SYS-046 | The GPGPU adapter shall preserve every actually accepted 16-bit raw source through a 16-entry remap scoreboard and use only AXI IDs `0x00..0x0F`. No source truncation, alias or ID reuse before terminal RLAST/B is allowed. | idea/07 | Ensures exact source recovery; prevents AXI ID collision | gpgpu_wrapper_owner | Opcode/source truth-table and top-source assertions; cross-read/write scoreboard; random accepted-source/backpressure; same-ID/reset tests | RTL | active | unchanged |
| SYS-047 | The HIPI bulk adapter shall use at most eight outstanding AXI IDs `0x10..0x17`; IDs `0x18..0xFF` are illegal. AR/AW shall provide opportunity-based two-requester round-robin progress. The independent control fabric shall remain usable under DRAM saturation. | idea/07 | Bounds HIPI resource consumption; guarantees control-path liveness | d2d_architect | ID-range assertions; eligible-opportunity fairness cover/proof; dual-master/W-stall stress; control-progress-under-backpressure test | RTL | active | unchanged |
| SYS-048 | The minimal host ABI shall freeze shadow descriptor, fixed-zero unused core ports, extended-width DPA/size validation, atomic doorbell commit, immutable active snapshot, completion and 64-bit first-fault record semantics plus `HOST_OWNED -> DEVICE_OWNED -> RESULT_READY -> HOST_OWNED` transitions. | idea/07 | Atomic ABI contract prevents torn/stale/duplicate launch | host_abi_owner | SystemRDL/ABI/RTL-use consistency; ownership/range assertions; stale completion, duplicate-doorbell, overflow and concurrent-access negative tests | RTL | active | changed |
| SYS-049 | Every top-level interface shall have one inventory entry covering logical-versus-physical scope, protocol, direction, width or explicit sizing blocker, clock, reset, pad/output-enable, owner, lifecycle, implementation status and evidence status. | idea/07 | Prevents interface gaps between architecture and implementation | system_architect | Interface-schema validation; MAS/RTL/pad/BSDL diff; unresolved-value owner and generated-pin-count audit | ARCH | active | unchanged |
| SYS-050 | Block-level PPA budgeting shall measure or estimate the frozen GPGPU first, allocate only the residual implementation target to wrappers/fabrics/HIPI/controller/DFx, record estimate provenance and reconcile the sum to `72 mm² / 18 W`; absent reports remain `unknown`, not zero or closed. | idea/07 | Prevents accounting errors from unknown-as-zero | physical_design_owner | `ppa_budget.yaml` schema; hierarchical Genus/Innovus/power reconciliation; unknown-status audit | SYNTH | active | unchanged |

### SYS-051 through SYS-060

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-051 | The AXI4 data fabric shall permit W-before-AW without treating it as an error, but shall accept at most one active W burst globally. Every read including error read shall return exactly `ARLEN+1` beats. B/R shall route only through valid BID/RID context. | idea/07 | AXI4 protocol compliance; prevents cross-master data corruption | interconnect_owner | Five-channel dependency/stability assertions; W-before-AW/AW-before-W/one-active-W/early-late-WLAST; BID/RID/beat-count scoreboard; dual-master/B/R-backpressure and stale-response tests | RTL | active | changed |
| SYS-052 | The control ingress shall have exactly one active HIPI-or-`SYSDBG_ACCESS` owner and at most one globally accepted AXI4-Lite operation. SYSDBG shall exist only in TEST/authorized DEV; LOCKED shall never enter the owner set. Full decode shall route only page 1 to GPGPU command slave and pages 0/2/3/4 to system slave. | idea/07 | Prevents ownership races, lifecycle bypass, and address aliasing | control_security_owner | Full-decode/ingress ownership FSM; AW/W skew and half-transaction switch; TAP reset; LOCKED-zero-request; page/high-bit/offset alias; access/strobe/side-effect/snapshot/action-order tests | RTL | active | changed |
| SYS-053 | HIPI ARQ shall be transparent above PAIF: CRC/TYPE error handling, discard mode and pointer/window replay shall not deliver duplicate AXI data or side effects. No project transport sequence may be inserted into the standard Packet/Flit payload. | idea/07 | Prevents duplicate side effects from link-layer replay; maintains standard compliance | d2d_architect | Pointer/window replay and duplicate-delivery fault injection; standard wire-format assertion; atomic descriptor and exactly-once side-effect scoreboard | RTL | active | unchanged |
| SYS-054 | The HIPI architecture shall identify the GB/T 46280.1-2025 through .5-2025 series parts used by each layer, record source version plus clause/table provenance, distinguish official status from provisional extraction and selected project profile, and block affected RTL on any unresolved value that changes ports, buffers, timeout or verification. | idea/07 | Prevents stale/courseware parameters from entering RTL | d2d_architect | Standard/profile/source matrix review; `HIPI_PROFILE_ID` consistency; open-item gate, authority-label and stale-profile tests | ARCH | active | changed |
| SYS-055 | Every 1024-bit AXI channel boundary shall have an explicit register-slice/skid/queue/dual-clock-FIFO and latency budget for the selected 500 MHz plan; no master, slave or CDC bridge may contain an input-to-output combinational path. | idea/07 | Prevents timing closure failure on wide datapath; enables pipelining | physical_design_owner | MAS pipeline/CDC-budget schema; combinational-loop lint; per-channel async FIFO/order/epoch checks; 500 MHz timing feasibility and latency reconciliation | SYNTH | active | changed |
| SYS-056 | Every KPI and unresolved architecture parameter shall have a machine-readable status, owner, close-by gate, required input, fail criterion and evidence path; a bare TBD, empty YAML value or target without metric profile shall fail the relevant architecture gate. | idea/07 | Prevents silent assumption; forces explicit ownership of unknowns | system_architect | `open_item_ledger.yaml` and `kpi_qualification.yaml` schema; owner/orphan/empty-value audit | ARCH | active | unchanged |
| SYS-057 | The package shall plan a TAP against the selected published IEEE 1149.1 baseline with `TCK/TMS/TDI/TDO`, profile-selected optional `TRST_n`, pad-level TDO output-enable, safe `BYPASS/IDCODE`, TEST-only BSDL-eligible boundary operations, TEST/authorized-DEV `SYSDBG_ACCESS` and TEST-only `INSTRUMENT_ACCESS`. LOCKED shall never own the AXI4-Lite ingress. | idea/07 | Defines TAP scope; prevents LOCKED-state debug backdoor | dft_debug_owner | TAP FSM/IR/DR/TDO-OE assertions; TMS/TRST/POR/system-reset matrix; lifecycle/unknown-opcode/no-LOCKED-owner/no-RISC-V negative tests; BSDL/pad consistency | ARCH | active | changed |
| SYS-058 | Logic-die DFT shall provide a safe test-mode arbiter, evidence-sized dedicated compressed-scan access, characterized ICG test bypass, per-functional-domain OCC-controlled at-speed capture, explicit asynchronous-domain exclusions, power-aware ATPG and complete per-fault-model denominator accounting. Partition count, external channels, chain count/length, compression and coverage thresholds shall remain `TBD-blocking` until post-synthesis evidence. | idea/07 | Evidence-sized DFT; prevents unfounded coverage claims | dft_owner | DFT planning-schema and banned-value scan; scan eligibility/DFT DRC; insertion/chain/compression/OCC/STA/power reports; denominator reports; pattern simulation | SYNTH | active | changed |
| SYS-059 | Memory-like objects shall be inventoried per instance as flop bank, inferred array, compiled macro, frozen-core array, DRAM behavioral storage or supplier physical memory. Product BIRA/BISR, spare capacity, fuse/NVM delivery, yield and repair-map access shall remain absent until real collateral exists. | idea/07 | Prevents false repair/yield claims from behavioral model seeds | dft_owner | Inventory-to-netlist mapping; per-instance MBIST/port-conflict/abort/invalid-state tests; repair-disabled and modeled remap/exhaust/retest regression; no-runtime-repair claim audit | SYNTH | active | unchanged |
| SYS-060 | The six-die physical assembly shall target IEEE 1838-2019 die-centric access. Serial order, FPP width/framing and aggregate pins shall not be frozen before supplier, test-time, microbump, routing, power and tester analysis. | idea/07 | Prevents premature freezing of multidie test topology | dft_owner | Provider/topology/collateral audit; present/missing-die reachability; FPP sizing; TSV open/short/coupling/lane-map tests; HIPI/1149.6 profile separation | ARCH | active | changed |

### SYS-061 through SYS-070

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-061 | For each DPA byte, the 1 GiB DRAM map shall use `[3:0]` byte-in-bank-slice, `[6:4]` bank-within-group and beat-chunk, `[8:7]` data layer, `[9]` bank group, `[19:10]` column and `[29:20]` row. One aligned 128-byte beat spans all eight `[6:4]` values in one layer/group gang. Each bank = 1024 rows x 1024 columns x 16 bytes = 16 MiB. | idea/07 | Deterministic address-to-storage bijection enables exhaustive verification | memory_architect | Exhaustive `2^23` aligned-line bijection plus all 128 byte offsets/line; gang/bank/row/column boundary and byte-mask tests | RTL | active | unchanged |
| SYS-062 | The DRAM controller/model shall use one shared 24-entry AXI transaction-context pool derived from 16+8 downstream IDs; read and write may each consume up to all 24 contexts. A 32-entry memory-operation queue is a separate sizing seed. `DRAM_MODEL_V0_COMPAT` shall expose `24/48/20/4/3900/32` timing seeds with explicit model-only naming. | idea/07 | Unified pool prevents false partitioning; timing seeds enable deterministic regression | memory_architect | Parameter-manifest/schema checks; all-read/all-write/mixed/R/B-stall sizing; model-seed measurement; scrub full-pass/deadline stress; ECC/RMW/init and containment injection | RTL | active | changed |
| SYS-063 | ASAP7 synthesis/P&R shall include the logic-die DRAM controller and digital shells while excluding blackbox storage arrays, base/data-die physical behavior and TSV/package models; reports shall not count excluded capacity as zero area or closed timing. | idea/07 | Prevents false PPA accounting from excluded blackboxes | physical_design_owner | File-list/blackbox audit; Genus/Innovus hierarchy report; claim reconciliation | SYNTH | active | unchanged |
| SYS-064 | Subject to archived final-clause evidence, the HIPI endpoint shall implement selected 128-bit standard-side AXI data units, 256-bit Packets and CN=1/2/3/4/5 mapping for AW/AR/WDATA/RDATA/WRSP, and PAIF `ready=1` as backpressure. Project baseline shall accept only 128-byte-aligned INCR source transactions. Write packing/read serialization shall preserve address order, ID, LAST and RESP. | idea/07 | Defines HIPI AXI/Packet boundary; prevents non-standard extension | d2d_architect | Clause/table provenance; 8:1 byte/strobe/LAST/RESP scoreboard; 8/16/120/128-beat boundaries; Packet/CN and PAIF polarity/backpressure tests | RTL | active | changed |
| SYS-065 | The selected architecture profile shall use `clk_hipi=500 MHz`, HIPI-only AXI, GB/T 46280.5-2025 2.5D NRZ behavioral target, CRC9 plus standard pointer/window ARQ, ECC10/FEC disabled, U0-only, and Packet/Flit credit, UDI, HAI/custom, U1/U2 and baseline loopback disabled/unadvertised. PAIF width/Packet slots, Flit payload, CPIF, ARQ configuration/buffer, Lane/macro/IO/rate, sideband mode/frequency, forwarded/recovered clock and package/SI/PI values shall remain `TBD-blocking` until derived from formal clauses. | idea/07 | Freezes selected vs disabled capabilities; blocks RTL on unresolved physical parameters | d2d_architect | Selected/disabled/TBD profile schema; CRC9 polynomial/seed and pointer/window ARQ tests; capability-negative tests; width/rate/bandwidth derivation and package evidence gates | RTL | evidence-pending | changed |
| SYS-066 | Execution shall be batch=1, one active sequence, device-local, forward-only autoregressive inference with greedy argmax; training, fine-tuning, dynamic batching, paging and multi-request serving shall remain disabled in profile v3. | idea/07 | Scope ceiling prevents unauthorized compute mode expansion | workload_architect | Parameter manifest checks; ABI/scheduler negative tests; banned-mode scan | ARCH | active | unchanged |
| SYS-067 | P1 shall freeze 361,821,120 total parameters, 361,758,720 matrix/tied-embedding W8 values, 62,400 FP32 non-matmul parameters, 5,652,480 FP32 group scales and a 384,618,240-byte packed image; native INT8 execution and full FP32 device mirror shall remain false. | idea/07 | Exact parameter accounting; prevents capacity overcommit | workload_architect | Converter arithmetic; image-layout validation; parameter-object assertions; CPU reference comparison | VERIF | active | unchanged |
| SYS-068 | The MEM1G_4H DPA aperture shall contain contiguous weight/KV/workspace/token-I/O/runtime/diagnostic-buffer/reserved regions of `416/96/192/16/16/32/256 MiB` from `0x00000000` through end-exclusive `0x40000000`. `START_PC` shall be 4-byte aligned and within the authorized kernel-text suballocation. | idea/07 | Fixed region layout prevents overlap/alias; START_PC validation prevents code injection | memory_architect | Generated-map sole-authority/mirror equality; overlap/alignment/range and START_PC tests; boundary/capacity tests | ARCH | active | changed |
| SYS-069 | P0/P1 acceptance shall keep `PROVISION-ONLY`, `WARM-TTFT/DECODE` and `COLD-E2E` as separate metric profiles with frozen prompt/output/context and 5-warmup/30-measured-run rules. P0/P1 provision-only targets are `100/1000 ms`; P1 warm TTFT/decode/median-ITL/p95-ITL targets are `5000 ms / 10 token/s / 100 ms / 150 ms`. | idea/07 | Prevents metric conflation; ensures reproducible benchmarking | performance_owner | KPI schema; payload-rate arithmetic; reproducible benchmark harness; trace/counter reconciliation; fixed-corpus quality run | VERIF | active | changed |
| SYS-070 | `/home/s8/Babel/ventus-gpgpu` shall generate exactly 285 unique one-module-per-file SystemVerilog entries from server-side Chisel/`parameters.scala`; source, parameter, generator, tool, module and verification manifests shall bind every output. The generated tree shall atomically replace `rtl/gpgpu`; source and target trees shall be byte-identical. | idea/07 | Deterministic regeneration; byte-identical ensures no hidden edit | rtl_release_owner | 285-entry/hash/partition/provenance checks; Verilator lint/C++ compile; atomic-replacement/rollback test; source-target tree diff; warning ledger | RTL | active | changed |

### SYS-071 through SYS-081

| ID | Statement | Source | Rationale | Owner | Verification | Phase | Status | Change Class |
|----|-----------|--------|-----------|-------|-------------|-------|--------|--------------|
| SYS-071 | The functional architecture shall define exactly four named independent-by-default 500 MHz/2.0 ns domains: `clk_sys/rst_sys_n`, `clk_gpgpu/rst_gpgpu_n`, `clk_mem/rst_mem_n`, and `clk_hipi/rst_hipi_n`. The four functional clocks shall be top-level primary inputs; the four project resets shall be internal reset trees derived from the sole external asynchronous `por_n`. | idea/07 | Establishes clock/reset topology; prevents hidden domain or runtime mux | clock_reset_owner | Cross-artifact domain/source/frequency diff; top-level port and module-clock lint; domain/reset ownership review | ARCH | active | changed |
| SYS-072 | `CLKPLAN_F0_500={500/500/500/500 MHz}` shall be the sole authoritative functional plan, with no synthesizable `ref_clk x20` generator. `JTAG_TCK_S0` and `SCANPLAN_S0` shall be frozen `target-not-demonstrated` planning profiles, not implementation facts. HIPI sideband and PHY forwarded/recovered clocks shall remain P5-derived `TBD-blocking`. | idea/07 | Single clock plan; prevents unauthorized frequency injection | clock_reset_owner | Clock/source/profile schema; selected-rate derivation; illegal-plan, CSR/build-manifest, test-clock maturity and consistency checks | ARCH | active | changed |
| SYS-073 | `por_n` shall glitch-freely and asynchronously assert each project-owned reset; release shall be synchronized to a qualified running local root/control leaf. Frozen `GPU.reset` is active-high synchronous: wrapper isolation shall act first, then clock shall restart with core reset held before release. | idea/07 | Correct reset sequencing for frozen active-high synchronous core | clock_reset_owner | RDC/reset-adapter and reset-consistency review; clock-stopped boot/reset tests; reset-with-outstanding, epoch convergence and stale-response assertions | RTL | active | changed |
| SYS-074 | The baseline shall contain no clock-plan strap, software frequency register, runtime DVFS, live root mux or combinational `clock & enable`. Four top-level roots remain running; only characterized-ICG generated leaves may be gated after protocol quiescence. | idea/07 | Prevents uncharacterized clock manipulation; ICG-only gating policy | clock_reset_owner | Register/strap/gate-structure absence review; quiesce/wake and runtime-switch negative tests; ICG/clock-source/blackbox/capability audit | SYNTH | active | unchanged |
| SYS-075 | The selected profile shall have SDC/MMMC and evidence covering four asynchronous 500 MHz primary roots, 25 MHz ancillary reference/monitor, generated ICG leaves, resolved HIPI and physical-memory clock boundaries, JTAG/scan/OCC modes, CDC/RDC/reconvergence and MTBF inputs, reset recovery/removal, clock-gating/min-pulse checks, pre/post-CTS and post-route setup/hold, no-unconstrained-path and exception diff. | idea/07 | Complete timing constraint coverage; prevents unconstrained-path escapes | clock_reset_owner | MMMC mode/corner/view schema; CDC/RDC/waiver audit; unresolved-clock gate; propagated-clock/report/exception reconciliation | SYNTH | active | changed |
| SYS-076 | Profile v3 shall define one authority/provenance chain: normative system contracts in idea/address-map artifacts, server `parameters.scala` for regeneration, generated `parameters.json`, exact source/tool/generator manifests, partitioned SV hashes and verification manifest. Mirrors shall be labeled and mismatches shall fail closed. | idea/07 | Single source of truth; drift detection | rtl_release_owner | Provenance schema and hash recomputation; dirty/untracked-source test; mirror mismatch and stale-manifest negative tests | RTL | active | new-required |
| SYS-077 | The external software deliverable shall include a deterministic checkpoint converter, versioned image builder/manifest validator, Ventus/OpenCL kernel set and operator schedule, HIPI host transport/driver, descriptor runtime, CPU numerical reference, result comparator and KPI harness. | idea/07 | Hardware without runtime software cannot demonstrate E2E; prevents missing-artifact escape | software_runtime_owner | Reproducible software build; image/schema validation; CPU/device golden comparison; missing-artifact gate | VERIF | active | new-required |
| SYS-078 | Provisioning shall wait for every bulk-write B response, then complete a provision fence/commit and validate byte count, model/profile/revision, region and memory/ECC validity before icache invalidation or doorbell. No on-chip cryptographic hash engine exists; any digest is host-generated. | idea/07 | Prevents partial-model launch; honest integrity boundary | host_abi_owner | AXI/software ordering litmus; partial/failure/reorder tests; ownership assertions; cryptographic-capability negative scan | RTL | active | new-required |
| SYS-079 | The wrapper shall drive `io_cycle_cnt[19:0]` from an epoch-local wrapper 64-bit cycle counter, pulse `io_icache_invalidate` for exactly one `clk_gpgpu` cycle only after kernel-text write/fence and full quiescence, and capture each `io_host_rsp` handshake exactly once into a slot-available completion mailbox correlated with expected WG ID, launch sequence and reset epoch. | idea/07 | Correct auxiliary port contract; prevents stale/duplicate completion | gpgpu_wrapper_owner | Aux-port waveforms/assertions; quiescent invalidate test; response stall/duplicate/mismatch/reset-epoch CDC tests; counter wrap/capability audit | RTL | active | new-required |
| SYS-080 | Power intent shall describe one logic supply domain with clock-gated ON/IDLE activity states only. No UPF power-off, retention, isolation, level shifting, PMIC or on-die power cut shall be claimed. The optional IRQ shall be `clk_sys`-originated, reset-low, level-high OR of source pending states and shall clear only through source-specific ACK/clear. | idea/07 | Honest power intent; prevents unimplementable UPF claims | low_power_physical_owner | UPF/hierarchy/capability negative scan; IRQ source/clear/reset tests; thermal containment latency and external-ack tests | SYNTH | active | new-required |
| SYS-081 | The operational-scenario matrix shall cover at least profile mismatch, provisioning/fence failure, normal launch/compute/completion/readback, memory UE, HIPI retrain, clock/reset loss, debug lifecycle authorization, DFT entry/exit and thermal containment. Every scenario shall define precondition, ordered actions, observable event, timeout owner, rollback, postcondition, test ID and evidence path. | idea/07 | Complete scenario coverage prevents cross-module gaps | system_architect | Scenario-schema completeness; directed E2E and negative regression; orphan scenario/test/evidence scan | VERIF | active | new-required |

---

## C. KPI Table

| KPI ID | Name | Target | Source | Provenance | Verification | Status |
|--------|------|--------|--------|------------|--------------|--------|
| KPI-001 | System clock frequency | 500 MHz (all 4 domains) | idea/05 CLKPLAN_F0_500 | Frozen architecture parameter | STA post-route | target-not-demonstrated |
| KPI-002 | Area planning ceiling | <= 80 mm² | idea/01 §Product intent | Architecture hard envelope | Genus/Innovus hierarchical report | target-not-demonstrated |
| KPI-003 | Area implementation target | <= 72 mm² | idea/01 §Product intent | 10% margin from ceiling | Genus/Innovus hierarchical report | target-not-demonstrated |
| KPI-004 | Power planning ceiling | <= 20 W | idea/01 §Product intent | Architecture hard envelope | Power analysis under named activity | target-not-demonstrated |
| KPI-005 | Power implementation target | <= 18 W | idea/01 §Product intent | 10% margin from ceiling | Power analysis under named activity | target-not-demonstrated |
| KPI-006 | P0 warm TTFT | <= 200 ms | idea/01 §Product intent | P0 stories15M FP32, 128-token prompt | Benchmark harness, 5-warmup/30-measured | target-not-demonstrated |
| KPI-007 | P0 decode throughput | >= 100 token/s | idea/01 §Product intent | P0 stories15M FP32, 128-token output | Benchmark harness | target-not-demonstrated |
| KPI-008 | P1 warm TTFT | <= 5000 ms | idea/06 §Workload metric boundary | P1 SmolLM2-360M W8, 256-token prompt | Benchmark harness, 5-warmup/30-measured | target-not-demonstrated |
| KPI-009 | P1 decode throughput | >= 10 token/s | idea/06 §Workload metric boundary | P1 SmolLM2-360M W8, 256-token output | Benchmark harness | target-not-demonstrated |
| KPI-010 | P1 median ITL | <= 100 ms | idea/06 §Workload metric boundary | P1 SmolLM2-360M W8, inter-token latency | Benchmark harness (median of 30 runs) | target-not-demonstrated |
| KPI-011 | P1 p95 ITL | <= 150 ms | idea/06 §Workload metric boundary | P1 SmolLM2-360M W8, inter-token latency | Benchmark harness (p95 of 30 runs) | target-not-demonstrated |
| KPI-012 | P0 provision-only | <= 100 ms | idea/06 §Workload metric boundary | P0 model load time (60.8 MB image) | AXI B response timing | target-not-demonstrated |
| KPI-013 | P1 provision-only | <= 1000 ms | idea/06 §Workload metric boundary | P1 model load time (384.6 MB image) | AXI B response timing | target-not-demonstrated |
| KPI-014 | P0 provision payload rate | >= 0.608 GB/s | idea/06 §Workload metric boundary | Derived from P0 image / 100 ms | HIPI bulk write throughput | target-not-demonstrated |
| KPI-015 | P1 provision payload rate | >= 0.385 GB/s | idea/06 §Workload metric boundary | Derived from P1 image / 1000 ms | HIPI bulk write throughput | target-not-demonstrated |
| KPI-016 | DRAM MEM-SEQ-RD sustained | >= 38.4 GB/s | idea/06 §Workload metric boundary | 60% of 64 GB/s peak, aligned/full-line | DRAM controller AXI read throughput | target-not-demonstrated |
| KPI-017 | P1 W8 perplexity degradation | <= 1.00% relative increase | idea/01 §Numerical policy | Wikitext-2 validation, 262144 tokens | CPU reference vs device comparison | target-not-demonstrated |
| KPI-018 | Cold E2E latency | TBD-blocking (OI-PERF-007) | idea/06 §Workload metric boundary | Must >= provision + warm TTFT | Full pipeline measurement | blocked |
| KPI-019 | P1 prefill compute lower bound | >= 37.1 GFLOP/s effective | idea/06 §Performance model | 185.25 GFLOP / 5 s warm TTFT | Trace-derived compute utilization | target-not-demonstrated |
| KPI-020 | P1 decode compute lower bound | >= 7.24 GFLOP/s effective | idea/06 §Performance model | 0.7236 GFLOP/token x 10 token/s | Trace-derived compute utilization | target-not-demonstrated |
| KPI-021 | P0 token correctness | greedy token exact-match vs CPU reference | idea/06 §P0-FUNCTIONAL | P0 stories15M FP32 functional golden | Token-by-token comparison | target-not-demonstrated |
| KPI-022 | P1 token correctness | greedy token exact-match vs same-format CPU reference | idea/06 §P1-CORRECTNESS | P1 W8 format CPU reference | Token-by-token comparison | target-not-demonstrated |
| KPI-023 | DRAM capacity | 1 GiB (1,073,741,824 bytes) | idea/03 §Geometry | 4 layers x 16 banks/layer x 16 MiB/bank | Address bijection test | frozen |
| KPI-024 | GPGPU outstanding budget | 16 (AXI IDs 0x00..0x0F) | idea/01 §Baseline contract | 16-entry source-to-ID scoreboard | Assertion + stress test | frozen |
| KPI-025 | HIPI outstanding budget | 8 (AXI IDs 0x10..0x17) | idea/01 §Dual-fabric | 8-entry transaction-to-ID scoreboard | Assertion + stress test | frozen |

---

## D. Acceptance Scenarios

### D.1 Compute Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| P0 stories15M FP32 functional golden | Greedy token exact-match vs CPU reference; operator atol<=1e-5, rtol<=1e-4 | test_report.json with token comparison, operator error histogram |
| P1 SmolLM2-360M W8 architecture target | Greedy token exact-match vs same-format CPU reference; Wikitext perplexity delta <= 1.00% | Converter validation, image manifest, token comparison, perplexity report |
| GPGPU wrapper launch/completion | Valid launch -> io_host_req accepted -> io_host_rsp captured with matching WG ID | Waveform assertions, launch_sequence correlation test |
| GPGPU memory adapter correctness | Raw A/D opcode/address/size/mask faithfully translated to AXI4; AXI error -> fail-stop | Truth-table regression, scoreboard, error injection test |

### D.2 HIPI Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| Link bring-up and compatibility | Sideband alive -> profile check -> training -> U0 -> SW compat -> READY | Link state transition test; mismatch rejection test |
| Bulk model provisioning | 128-byte aligned writes, full WSTRB, 8:1 pack, B terminal -> fence | Byte-count/RESP/ownership assertion; partial-write rejection |
| Control command path | AXI4-Lite descriptor write -> doorbell -> GPGPU launch | CSR access/side-effect/atomic commit test |
| ARQ replay transparency | CRC error -> discard -> replay -> single PAIF delivery | Fault injection; no-duplicate scoreboard |

### D.3 DRAM Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| Sequential read bandwidth | >= 38.4 GB/s sustained at 500 MHz, full-line aligned INCR | Traffic generator + throughput measurement report |
| Address bijection | Every aligned 128-byte line maps uniquely to {layer, group, row, column} gang | Exhaustive 2^23 line sweep |
| ECC SECDED | Single-bit corrected + CE counted; double-bit detected + UE + SLVERR | Fault injection per bank-slice |
| Valid initialization | Uninitialized read -> UNINITIALIZED_READ fault (not silent zero) | Pre-init read test |
| Partial write RMW | Non-full WSTRB -> atomic RMW with ECC rebuild; old UE aborts | Partial-write + old-data-UE test |

### D.4 Control/System Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| Cold boot to OPERATIONAL | POR -> controller sequence -> all gates pass -> activity=OPERATIONAL | Boot simulation trace |
| Address decode correctness | DRAM/CSR/default-deny exhaustive; no alias; LDS never reaches PA | 65-bit range arithmetic formal proof |
| Firewall default-deny | Pre-compatibility: all bulk/command denied | Negative access matrix test |
| System controller FSM | Six-state transitions correct; no hidden master; no firmware | State/IO coverage; capability-negative scan |

### D.5 Clock/Reset Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| Four-domain CDC correctness | All crossings in matrix; Gray/sync/epoch correct | CDC/RDC static analysis report |
| Reset sequencing | por_n -> sync release per domain in defined order | Reset sequence waveform |
| Frozen GPU reset adaptation | Active-high synchronous; wrapper isolate -> clock restart -> hold -> release | Reset adapter test |
| ICG leaf gating | Quiesce-ack -> ICG gate -> wake -> no stale response | Gating/wake regression |

### D.6 DFT Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| TAP access | BYPASS/IDCODE in all states; LOCKED: no bus owner; TDO OE controlled | TAP FSM test |
| SYSDBG access | TEST/authorized-DEV only; quiescent handover | Lifecycle/handover test |
| Test mode entry/exit | Functional quiesce -> test clocks -> destructive invalidation -> reinit | Entry/exit regression |

### D.7 Security Domain

| Scenario | Pass Criteria | Required Evidence |
|----------|--------------|-------------------|
| Lifecycle state enforcement | TEST/DEV/LOCKED correctly gate debug/control access | Per-state access matrix test |
| Auth-result model | Mismatch/pass/fail injection produces correct behavior | Auth-result fault injection test |
| No crypto false claims | No RoT, no secure boot, no crypto hash capability advertised | Capability-claim scan |

---

## E. Required Artifacts (73 items)

### arch_spec/SYS/ (63 artifacts)

| # | Artifact | Owner Stage | Gate |
|---|----------|-------------|------|
| 1 | system_architecture.md | ARCH | G2 |
| 2 | system_operational_scenarios.md | ARCH | G2 |
| 3 | system_activity_interface_matrix.yaml | ARCH | G2 |
| 4 | chiplet_identity_and_compatibility.yaml | ARCH | G2 |
| 5 | logic_die_partitioning.md | ARCH | G2 |
| 6 | gpgpu_parameter_and_generation_provenance.json | ARCH | G2 |
| 7 | workload_target_open_llm_profiles.md | ARCH | G2 |
| 8 | model_quantization_and_image_contract.yaml | ARCH | G2 |
| 9 | model_image_manifest.schema.json | ARCH | G2 |
| 10 | model_memory_region_map.yaml | ARCH | G2 |
| 11 | llm_operator_and_execution_schedule.md | ARCH | G2 |
| 12 | software_runtime_contract.yaml | ARCH | G2 |
| 13 | llm_acceptance_matrix.yaml | ARCH | G2 |
| 14 | ventus_reuse_contract.md | ARCH | G2 |
| 15 | gpgpu_subsystem_wrapper_contract.md | ARCH | G2 |
| 16 | gpgpu_tl_to_axi_adapter_contract.md | ARCH | G2 |
| 17 | source_id_remap_contract.md | ARCH | G2 |
| 18 | gpgpu_auxiliary_port_and_completion_contract.md | ARCH | G2 |
| 19 | dual_axi_fabric_contract.md | ARCH | G2 |
| 20 | axi_channel_ownership_and_burst_contract.md | ARCH | G2 |
| 21 | wide_datapath_pipeline_budget.yaml | ARCH | G2 |
| 22 | top_level_interface_inventory.yaml | ARCH | G2 |
| 23 | traffic_matrix.yaml | ARCH | G2 |
| 24 | d2d_transport_profile.md | ARCH | G2 |
| 25 | d2d_traffic_class_and_cn_mapping.md | ARCH | G2 |
| 26 | hipi_standard_profile_matrix.yaml | ARCH | G2 |
| 27 | hipi_paif_cpif_data_type_and_width_contract.yaml | ARCH | G2 |
| 28 | hipi_crc_arq_replay_profile.yaml | ARCH | G2 |
| 29 | hipi_link_lifecycle_training_contract.md | ARCH | G2 |
| 30 | hipi_management_debug_trace_contract.md | ARCH | G2 |
| 31 | memory_subsystem_contract.md | ARCH | G2 |
| 32 | dram_blackbox_model.md | ARCH | G2 |
| 33 | dram_blackbox_architecture.yaml | ARCH | G2 |
| 34 | dram_stack_geometry_and_address_map.yaml | ARCH | G2 |
| 35 | dram_timing_refresh_ras_model.yaml | ARCH | G2 |
| 36 | dram_stack_controller_contract.md | ARCH | G2 |
| 37 | dram_stack_tsv_contract.md | ARCH | G2 |
| 38 | memory_ownership_and_firewall_contract.md | ARCH | G2 |
| 39 | provision_and_readback_fence_contract.md | ARCH | G2 |
| 40 | address_map_and_system_control_contract.md | ARCH | G2 |
| 41 | host_runtime_abi.md | ARCH | G2 |
| 42 | minimal_host_command_abi.md | ARCH | G2 |
| 43 | boot_lifecycle_security.md | ARCH | G2 |
| 44 | security_threat_model.md | ARCH | G2 |
| 45 | fixed_function_control_resilience_contract.md | ARCH | G2 |
| 46 | ras_fault_containment.md | ARCH | G2 |
| 47 | dfx_test_access.md | ARCH | G2 |
| 48 | jtag_tap_and_debug_access.md | ARCH | G2 |
| 49 | dft_scan_atpg_mbist_plan.yaml | ARCH | G2 |
| 50 | multidie_test_access_and_tsv_bist.md | ARCH | G2 |

| 51 | test_access_port_inventory.yaml | ARCH | G2 |
| 52 | package_phy_thermal_contract.md | ARCH | G2 |
| 53 | package_stack_budget.yaml | ARCH | G2 |
| 54 | clock_domain_frequency_plan.yaml | ARCH | G2 |
| 55 | clock_generation_and_test_clock_contract.md | ARCH | G2 |
| 56 | clock_reset_crossing_matrix.yaml | ARCH | G2 |
| 57 | multiclock_mmmc_scenarios.yaml | ARCH | G2 |
| 58 | power_state_table.yaml | ARCH | G2 |
| 59 | power_supply_and_thermal_containment_contract.yaml | ARCH | G2 |
| 60 | physical_flow_contract.md | ARCH | G2 |
| 61 | ppa_budget.yaml | ARCH | G2 |
| 62 | performance_model.md | ARCH | G2 |
| 63 | workload_performance_budget.yaml | ARCH | G2 |
| 64 | kpi_qualification.yaml | ARCH | G2 |
| 65 | complexity_budget_and_phase_gates.md | ARCH | G2 |
| 66 | open_item_ledger.yaml | ARCH | G2 |
| 67 | requirement_traceability.yaml | ARCH | G2 |

### arch_spec/ID/ (5 artifacts)

| # | Artifact | Owner Stage | Gate |
|---|----------|-------------|------|
| 68 | address_map.yaml | ARCH | G2 |
| 69 | interrupt_map.yaml | ARCH | G2 |
| 70 | requester_id_map.yaml | ARCH | G2 |
| 71 | chiplet_id_map.yaml | ARCH | G2 |
| 72 | error_code.yaml | ARCH | G2 |

### arch_spec/REG/ (1 artifact)

| # | Artifact | Owner Stage | Gate |
|---|----------|-------------|------|
| 73 | system_registers.rdl | ARCH | G2 |

---

## F. Blocked Items Register

| ID | Domain | What is Missing | Why it Cannot be Guessed | Resolver | Close-by Gate |
|----|--------|----------------|-------------------------|----------|---------------|
| AMB-001 | HIPI | Authorized final P2/P3/P5 clause and table text | Standard text required for compliance verification | External (standards body) | G2_ARCH |
| AMB-002 | HIPI | PAIF width implementation, Flit field layout, CPIF serialization | Must be derived from final clause text | d2d_architect + clause evidence | G2_ARCH |
| AMB-003 | HIPI | ARQ TX_NUM, DET_NUM, replay buffer depth | Configuration depends on final P3 clause + implementation budget | d2d_architect | G4_READY_FOR_RTL |
| AMB-004 | HIPI | Lane/macro/IO/rate/bump/package/SI/PI | Physical parameters require package evidence | package_architect | G4_READY_FOR_RTL |
| AMB-005 | Clock | PLL/clock-conditioner macro parameters | No macro/IP selected for ASAP7 research flow | clock_reset_owner | G2_ARCH |
| AMB-006 | Clock | ref_clk measurement/startup qualification windows | Reference tolerance needs library characterization | clock_reset_owner | G2_ARCH |
| AMB-007 | DFT | Scan chain width/topology/pin-mux | Requires post-insertion evidence from Modus or equivalent | dft_owner | SYNTH |
| AMB-008 | DFT | ATPG coverage denominator and exclusion list | Requires blackbox/X/exclusion enumeration | dft_owner | SYNTH |
| AMB-009 | DFT | All DFT width/partition/compression values | Evidence-sized post-insertion report required | dft_owner | SYNTH |
| AMB-010 | DFT | HIPI test/loopback profile | Requires security review + endpoint behavior evidence | dft_owner | G4_READY_FOR_RTL |
| AMB-011 | PPA | Named MMMC corner for area/timing closure | Requires SDC/MMMC evidence | physical_design_owner | SYNTH |
| AMB-012 | PPA | Activity/workload assumptions for power | Requires activity factor + workload trace | physical_design_owner | SYNTH |
| AMB-013 | PPA | Thermal model parameters | Requires package thermal model | package_architect | PD |
| AMB-014 | Performance | Cold end-to-end timing target | Requires provision + warm TTFT + overhead measurement | performance_owner | VERIF |
| AMB-015 | DRAM | Read-return and maintenance reserve queue sizing | Requires traffic analysis + worst-case buffering | memory_architect | G3_MAS |
| AMB-016 | Clock | HIPI sideband clock derivation from P5 | Requires P5 profile closure | d2d_architect | G4_READY_FOR_RTL |
| AMB-017 | Clock | Total clk_sys loss retention/readout | Requires independent AON/ref-domain storage evidence | clock_reset_owner | G2_ARCH |
| AMB-018 | DFT | TRST_n pin presence | Requires package/pad/TAP physical profile | dft_owner | G4_READY_FOR_RTL |
| AMB-019 | Clock | Quantitative ASAP7 MTBF (no calibrated tau/T0) | Requires library metastability characterization | clock_reset_owner | SYNTH |

Total blocked items: 19 (all severity=blocking from ambiguity ledger)

---

## G. Traceability

### G.1 Requirement to KPI Mapping

| Requirement | KPIs |
|-------------|------|
| SYS-025, SYS-071, SYS-072 | KPI-001 (500 MHz) |
| SYS-045 | KPI-002, KPI-003, KPI-004, KPI-005 (PPA envelope) |
| SYS-026, SYS-069 | KPI-006 through KPI-015 (performance targets) |
| SYS-030, SYS-061, SYS-062 | KPI-016 (DRAM bandwidth), KPI-023 (capacity) |
| SYS-067 | KPI-017 (perplexity) |
| SYS-069 | KPI-018 (cold E2E), KPI-019, KPI-020 (compute bounds) |
| SYS-026 | KPI-021, KPI-022 (correctness) |
| SYS-046 | KPI-024 (GPGPU outstanding) |
| SYS-047 | KPI-025 (HIPI outstanding) |

### G.2 Requirement to Artifact Mapping (representative)

| Requirement Range | Key Artifacts (by #) |
|-------------------|---------------------|
| SYS-001..003 (system/controller) | 1, 2, 3, 45, 46 |
| SYS-004..005, 034, 053-054, 064-065 (HIPI) | 24-30 |
| SYS-006..009, 032 (address/memory semantics) | 38, 39, 40, 68 |
| SYS-010, 024, 029-030, 061-062 (DRAM) | 31-37 |
| SYS-018, 027, 033, 048 (host ABI/wrapper) | 15-18, 41, 42 |
| SYS-020-022, 046-047, 051 (fabric/topology) | 5, 19, 20, 22, 23 |
| SYS-041, 071-075 (clock/reset/CDC) | 54-57 |
| SYS-043, 057-060 (DFT/JTAG) | 47-51 |
| SYS-045, 050, 055 (PPA/physical) | 60, 61, 62 |
| SYS-076, 070, 021, 031 (provenance) | 6, 14 |
| SYS-077 (software runtime) | 7, 8, 9, 11, 12, 13 |
| SYS-081, 038 (scenarios) | 2, 65 |
| SYS-044, 056 (traceability/open items) | 66, 67 |

### G.3 Requirement to Module Ownership (preview)

| Module | Owned Requirements |
|--------|-------------------|
| gpgpu_chiplet_top (M01) | SYS-020, SYS-049, SYS-071 |
| clock_reset_manager (M02) | SYS-041, SYS-071-075 |
| local_system_controller (M03) | SYS-001, SYS-016, SYS-037, SYS-038 |
| security_policy_agent (M04) | SYS-002, SYS-013, SYS-019, SYS-039 |
| system_csr (M05) | SYS-008, SYS-017, SYS-044, SYS-056, SYS-080 |
| ctrl_ingress_mux (M06) | SYS-052 |
| axil_ctrl_fabric_1m2s (M07) | SYS-022 (control), SYS-052 |
| gpgpu_subsystem_wrapper (M08) | SYS-021, SYS-027, SYS-028, SYS-032, SYS-046, SYS-079 |
| hipi_endpoint (M09) | SYS-004, SYS-005, SYS-034, SYS-036, SYS-053-054, SYS-064-065 |
| dram_stack_controller (M14) | SYS-010, SYS-024, SYS-030, SYS-061-063 |
| dram_stack_blackbox (M15) | SYS-029, SYS-031 |
| jtag_tap_sysdbg_gateway (M16) | SYS-057 |
| axi_mem_fabric_2m1s (M13) | SYS-003, SYS-012, SYS-015, SYS-022, SYS-047, SYS-051, SYS-055 |

---

*End of PRD candidate.*
