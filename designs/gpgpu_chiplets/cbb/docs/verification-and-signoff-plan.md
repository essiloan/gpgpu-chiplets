# CBB Verification and Signoff Plan

## Objective

Provide reproducible evidence for each CBB while keeping unit, protocol, CDC,
synthesis, and physical claims separate.

## Evidence Ladder

| gate | required evidence | current v2 state |
|---|---|---|
| syntax and parameter legality | Verilator RTL lint, elaboration assertions | pass in staged run |
| assertion elaboration | complete SVA bind-deck lint | pass; runtime bind limitation recorded |
| directed behavior | C++ reference checks and negative cases | 10/10 targets pass |
| functional coverage | planned points parsed from test output | 59/59, 100% |
| code coverage | real merged line/branch/toggle values | produced; below threshold |
| CDC/RDC | structural recognition, reset analysis, reviewed waivers | pending concrete hierarchy |
| formal | safety and bounded liveness by target | target matrix exists; engine proof pending |
| synthesis | Genus lint/elaboration/QoR smoke | pending integration profile |
| protocol integration | AXI/HIPI project-level assertions, scoreboards and reset cases | pending top-level MAS/RTL |
| physical/signoff | STA, CTS, routing, extraction, DFT and RAS evidence | pending; no ASAP7 closure claim |

## Unit Test Matrix

| target | principal checks |
|---|---|
| `sync_fifo` | reset empty, fill/full, blocked write, full replacement, ordering, clear |
| `async_fifo` | reset flags, full, blocked write, pointer synchronization, ordered drain, credit return |
| `arbiters` | both fixed-priority directions, mask, one-hot round-robin rotation, consume hold |
| `req_ack_sync` | source busy, bundled-data stability, destination hold, acknowledgement pulse, reuse |
| `reset_domain_controller` | POR, minimum hold, sticky clear, software cause, drain timeout, clock loss |
| `stream_router` | selection/route, ready propagation, payload mapping, invalid index errors |
| `axi_lite_register_slice` | AW/W permutations, independent issue, B/R stability, partial drain, decouple block |
| `sram_1p` | full write/read, byte lane, zero BE, invalid address, reset control |
| `integrity` | clean SECDED, all single bits, all double-bit pairs, overall parity, parity mismatch |
| `flow_control` | skid/register retention, scoreboard duplicate/clear, pulse CDC, reset release |

## Assertion Classes

- valid/ready payload stability under backpressure;
- FIFO count/full/empty consistency and no illegal write acceptance;
- one-hot grant and grant legality;
- credit range, idle and sticky error visibility;
- Gray pointer one-bit-or-hold transition;
- req/ack ready/busy, ack pulse and destination data stability;
- reset release after clock readiness and forced-reset logging;
- AXI4-Lite AW/W/AR/B/R payload stability and decoupled idle blocking;
- SRAM error/read-valid exclusion;
- SECDED classification exclusivity, poison mapping, and clean round trip.

Assertions are guarantees. Formal assumptions such as eventual downstream
ready, coordinated reset, and legal producer stability must remain in formal
harnesses and must never be hidden inside guarantee modules.

## Coverage Gates

The project gate from `wiki/verification` is:

| metric | threshold |
|---|---:|
| functional | 100% |
| line | 100% |
| branch | >=95% |
| toggle | >=90% |

Staged Verilator 5.050 evidence on 2026-07-11 reported:

| metric | result | gate |
|---|---:|---|
| functional | 59/59 = 100% | pass |
| line | 79/86 = 91.9% | fail |
| branch | 119/132 = 90.2% | fail |
| toggle | 1866/4028 = 46.3% | fail |

The staged run is valid unit evidence but is not synthesis-readiness evidence.
The generated report must preserve `ready_for_synth=false` until all mandatory
metrics and non-coverage gates close.

## Required Negative Cases Before Integration Qualification

- req/ack reset during outstanding transfer under the selected reset policy;
- async FIFO independent reset and stale pointer handling under approved architecture;
- FIFO illegal parameter jobs expected to fail elaboration;
- credit free of inactive/illegal IDs and simultaneous alloc/free policy;
- AXI4-Lite reset or decouple at each partial AW/W/B/AR/R state;
- reset controller simultaneous causes, clear-vs-new-cause priority and dependency audit;
- SRAM macro-model equivalence and selected read-under-write behavior;
- SECDED representative 3+ bit aliases documented as outside guarantee;
- integration backpressure loops and timeout/forward-progress behavior.

## Formal Targets

Formal work should prioritize safety before liveness:

1. FIFO occupancy bounds, no underflow/overflow, ordering witness.
2. Skid/register no loss/duplication.
3. Arbiter one-hot/grant legality, then bounded fairness under consume assumptions.
4. Req/ack one accept per request and eventual idle under eventual ack.
5. AXI4-Lite no B without accepted AW+W and no R without accepted AR.
6. Reset controller release only after hold/clock readiness and forced cause on timeout.
7. SECDED exhaustive one/two-bit properties for selected widths.

No formal engine proof is claimed by the YAML target inventory alone.

## CDC/RDC Gate

Simulation cannot model metastability. Integration qualification requires:

- exact clock definitions and relationships;
- synchronizer and Gray-pointer recognition;
- bundled-data req/ack stability and timing intent;
- reset assertion/release and reconvergence analysis;
- instance-specific waiver records with owner, reason, evidence and expiration;
- review of reset during outstanding protocol state.

Wildcard module-name waivers are templates only and cannot be promoted to
signoff waivers.
