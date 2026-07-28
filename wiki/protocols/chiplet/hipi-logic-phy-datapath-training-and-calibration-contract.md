---
title: "HIPI Logic PHY Datapath Training and Calibration Contract"
type: protocol-note
status: reviewed
scope: "Babel/cadence_harness gpgpu_chiplets HIPI Logic PHY"
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md"
  - "local:wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=66-84"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, synthesis, physical-design]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "area/verification"
  - "area/physical-design"
  - "concept/hipi"
  - "concept/link-training"
  - "concept/lane-repair"
  - "status/design-relevant"
confidence: high
created: 2026-07-14
updated: 2026-07-14
aliases: [HIPI LPHY contract, HIPI training and calibration contract]
---

# HIPI Logic PHY Datapath Training and Calibration Contract

## Purpose and Boundary

本文把 PDF p.66-p.84 的 Logic PHY 内容转化为工程 contract。适用对象是数字 Logic PHY、CPIF wrapper、sideband controller、training controller 和 EPHY control adapter；不定义模拟 TX/RX 电路，也不声称实现 GB/T 46280.4/.5 电气合规。

```text
Data Link
  <-> CPIF data/control/event
  <-> Logic PHY
       TX dispatch/scramble/map/BIST mux
       RX inverse-map/descramble/reorder/check
       training and repair controller
       sideband controller
       EPHY calibration command/status adapter
  <-> Electrical PHY
  <-> package Lane/macro
```

Layer ownership must remain explicit:

- Link Layer owns framed Flit, Header/Tail CRC/ECC and ARQ.
- Logic PHY owns lane distribution, PRBS/pattern generation/check, logical repair mapping, reorder and training orchestration.
- Electrical PHY owns sampler/driver behavior, Offset/Vref/PI/DCDL physical implementation and electrical measurements.
- Package profile owns lane/bump orientation, spare IO topology and physical connectivity.

## Configuration Object

Logic PHY must consume one versioned, immutable active profile:

```yaml
hipi_lphy_profile:
  profile_version:
  package_type: 2D_or_2p5D
  encoding: NRZ
  lane_count_tx:
  lane_count_rx:
  data_io_per_lane:
  block_bits:
  serial_parallel_ratio:
  bandwidth_mode:
  prbs_polynomial: x10_plus_x7_plus_1
  prbs_seed_per_io: []
  scramble_enable:
  lane_reverse_map: []
  bit_swap_map: []
  repair_map: []
  sideband_mode: serial_or_parallel
  supported_training_steps: []
  training_pattern_set:
  timeout_policy:
```

Phase A 当前只允许 `encoding: NRZ`。PDF p.72-p.79 的 PAM3 配置和 p.100 的 PAM4 展望均不形成已支持 capability。

## Active/Shadow Configuration

Lane mapping、swap、reversal、repair、PRBS seed、serial/parallel ratio 和 training pattern 不能在 active traffic 中逐字段更新。必须采用：

1. Software/firmware writes shadow registers.
2. Hardware validates ranges, uniqueness and spare-resource legality.
3. Local and remote profiles exchange version/capability digest over the management path.
4. Traffic is quiesced and link enters training/config state.
5. One atomic commit moves shadow profile to active profile.
6. TX and RX transformation versions change on the same training epoch.
7. Any failed validation leaves the previous active profile intact.

Required invariants:

- `lane_reverse_map` is a permutation over active lanes.
- `bit_swap_map` is a permutation within the selected block/lane width.
- `repair_map` does not assign one spare IO to multiple failed IOs.
- A physical IO is either active data, spare, clock, sideband or unused, never multiple roles.
- RX inverse map exactly reverses the active TX map for the corresponding direction.

## TX Datapath Contract

PDF p.69-p.71 提供发送流水线。工程顺序定义为：

```text
CPIF payload input
  -> payload/block boundary check
  -> dispatch to logical lanes
  -> optional training/BIST source mux
  -> per-IO PRBS10 scrambling for normal data
  -> bit-swap permutation
  -> lane reversal/orientation mapping
  -> repair substitution
  -> EPHY parallel TX interface
```

### Dispatch

- Dispatch mode must be profile-defined, for example byte interleave or fixed block interleave.
- Block boundary cannot depend on instantaneous backpressure.
- The same committed profile must drive RX reorder.
- Partial CPIF item is not released to EPHY until all required lane slices are available.
- Reduced bandwidth mode must define which lanes remain active and how logical ordering is preserved.

### PRBS and Scrambling

- PRBS10 polynomial is represented as `1 + x^7 + x^10` in the current note set.
- Seed must never be the prohibited all-zero state if the selected implementation would lock there.
- Each IO has independent state unless the formal profile says otherwise.
- Scrambler reset/seed load occurs only at a defined training epoch.
- TX and RX must agree on seed, phase and enable before normal data.
- PRBS training/check mode and normal-data scrambling are distinct states even if they reuse the generator.

### BIST Source Selection

Training/BIST pattern selection must be glitch-free and state-controlled. Normal CPIF data cannot be consumed while BIST owns the datapath unless it is explicitly buffered. Entry and exit require a quiescent boundary and a new `data_valid_epoch`.

## RX Datapath Contract

The RX pipeline is the inverse of the committed TX transformations:

```text
EPHY parallel RX interface
  -> repair inverse/substitution status
  -> lane orientation and bit-swap inverse
  -> optional PRBS descramble/check
  -> lane deskew and reorder
  -> block/payload reconstruction
  -> training Data Check or normal CPIF payload output
```

PDF p.72 places Offset/Vref and PI/DCDL in the receive pipeline. For implementation ownership, Logic PHY issues commands and consumes completion/results, while EPHY performs the physical calibration. The digital pipeline must not fabricate analog convergence.

### Integrity Boundary Correction

PDF p.72/p.75/p.82 associates `Data Check` with CRC/ECC and PRBS. This conflicts with the standard layer split described elsewhere in the same courseware:

- Flit Header/Tail CRC/ECC belongs to Data Link.
- Logic PHY training Data Check owns PRBS/pattern compare, mismatch count and BER-oriented statistics.
- Logic PHY can report lane corruption to Link Layer, but it must not silently correct or reinterpret Link Layer CRC/ECC fields.
- Digital PRBS error count is not an analog eye-diagram measurement.

## Calibration Command Contract

| calibration | Logic PHY responsibility | EPHY responsibility | completion evidence |
|---|---|---|---|
| Offset | select lane, issue start, enforce timeout, record result | adjust receiver offset element and evaluate residual | done/fail, code, iteration count, residual metric |
| Vref | select pattern/range, issue sweep/algorithm command | adjust decision threshold | done/fail, selected code, margin metric |
| CDA / PI | request clock-data alignment | change sampling phase | done/fail, selected phase, edge/margin status |
| DCDL | request fine delay adjustment if implemented | change delay element | done/fail, tap code, range/overflow |
| Deskew | coordinate lane marker/pattern and capture | provide lane arrival samples | per-lane delay, valid mask, out-of-range mask |
| Reorder | infer/verify logical ordering | expose received pattern | committed permutation and confidence/status |
| Data Check | select PRBS/user pattern, measurement interval | deliver sampled data/status | bit count, error count, lock/loss-of-lock |

PI/DCDL are implementation methods from PDF p.74, not mandatory HIPI structures. A design that uses another EPHY calibration mechanism can satisfy the same command/status contract.

## Training State Machine

### Project-Level Main FSM

```text
RESET
  -> DOMAIN_RELEASE
  -> SIDEBAND_BOOTSTRAP
  -> PROFILE_VALIDATE
  -> EPHY_INIT
  -> TRAINING
  -> DATA_READY
  -> ACTIVE

Any state:
  profile_mismatch / timeout / fatal_error -> ERROR
ACTIVE:
  retrain_request / low_power_exit / quality_alarm -> QUIESCE -> TRAINING
ERROR:
  policy retry -> RESET or PROFILE_VALIDATE
  retry exhausted -> FATAL_LINK_FAULT
```

PDF p.79 的 `INIT -> TRAINING -> DATA_READY` 是实现骨架；上表增加 profile validation、quiesce 和 fatal ownership，以避免未协商参数直接驱动 PHY。

### Training Step Descriptor

Training steps are data, not hard-coded state names:

```yaml
training_step:
  id:
  enable:
  request_opcode:
  pattern_id:
  lane_mask:
  max_iterations:
  timeout_cycles:
  pass_rule:
  retry_target:
  failure_severity:
```

The selected P4/P5 profile determines mandatory/optional steps and patterns. PDF p.82 的 `Offset -> Vref -> PI/DCDL -> Deskew -> Reorder -> Data Check` 属于课程实现序列；正式标准摘要中的全训练/简化训练命令仍是合规参考。

### Entry and Exit Criteria

`TRAINING` entry requires:

- local resets synchronously released;
- sideband command/status path operational;
- stable required clocks and EPHY initialized;
- local and remote profile/capability match;
- no normal-data ownership in CPIF/Lane pipeline;
- active mapping committed and counters cleared for the new epoch.

`DATA_READY` requires:

- every enabled mandatory step passed for every required lane;
- no repair conflict or unmapped active IO;
- PRBS/pattern checker lock and measurement interval complete;
- sideband/CPIF completion acknowledged;
- first-error and timeout state clear for this epoch.

`traffic_enabled` must be a later project-level gate; `DATA_READY` alone does not authorize debug/security-sensitive traffic.

## Timeout and Retry Policy

PDF p.79 gives about 10 ms from power-up to training entry; p.82 gives about 50 ms for full training. These values are example defaults only. Store timeout in both cycles and time-unit metadata:

```yaml
training_timeout:
  clock_hz:
  per_step_cycles:
  total_cycles:
  max_step_retries:
  max_full_retries:
  watchdog_owner: hardware_or_firmware
```

Rules:

- Counter width must cover the maximum configured timeout without wrap.
- Every retry increments a persistent counter and captures failing step/lane/result.
- Retry must restore a documented baseline, not jump into a stale calibration state.
- Repeated failure escalates to degraded width, repair, full retrain or fatal according to policy.
- Firmware intervention cannot bypass profile mismatch or mandatory training evidence.

## Lane Repair and Degraded Operation

When a lane/IO fails:

1. Freeze new data at a committed boundary.
2. Record failing physical IO, logical lane, test pattern and error count.
3. Validate a legal spare assignment.
4. Commit a new repair map in a new epoch.
5. Re-run all steps invalidated by the map change, at minimum reorder and data check.
6. Reconcile Link Layer state before traffic resumes.

Reduced bandwidth is a negotiated state, not a unilateral local optimization. QoS, buffer depth, Credit capacity and timeout budgets may need recalculation after lane reduction.

## CPIF and Sideband Interaction

- CPIF Event clocks required for control completion remain active when the data clock is gated.
- Event request, command, acknowledge and status form one transaction with timeout and duplicate detection.
- Cross-Die sideband and local CPIF Event are different interfaces even if they reuse opcode values.
- Sideband bootstrap must work before the main data path and through low-power/retrain states required by profile.
- Unsupported opcode returns a deterministic status and never changes active mapping.
- Replayed or duplicated sideband command must be idempotent or carry a transaction identifier/epoch.

## CDC, Reset and Clocking

Common domains may include config/APB, link/CPIF, sideband, TX lane, RX lane and EPHY calibration clocks. Required controls:

- Static profile buses cross with a shadow/commit handshake, not independent bit synchronizers.
- Pulse events use req/ack toggle or asynchronous queue semantics.
- Multi-bit measurement results use handshake-stable data or asynchronous FIFO.
- Asynchronous reset may assert globally, but release is synchronized once per destination domain.
- No combinational path crosses unrelated clocks.
- CDC/RDC waivers identify source, destination, synchronizer, reconvergence analysis and owner.
- EPHY-generated clocks are represented as generated clocks with explicit phase/frequency relation where known.

## Registers and Telemetry

Minimum architecture-visible state:

```yaml
lphy_status:
  active_profile_version:
  training_epoch:
  main_state:
  current_step:
  current_lane_mask:
  data_ready:
  traffic_ready:
  sideband_ready:
  ephy_ready:
  active_lane_mask:
  repaired_io_mask:
  degraded_width:
  prbs_lock_mask:
  first_failed_step:
  first_failed_lane:
  timeout_count:
  retrain_count:
  per_lane_error_count: []
  per_lane_calibration_code: []
```

Configuration writes in ACTIVE either update shadow state only or return an error. Readback distinguishes requested, validated, committed and active values.

## Debug and Fault Containment

- First failure snapshot is captured before automatic retry overwrites evidence.
- Counters saturate or expose overflow; they never silently wrap during long BER runs.
- A bad lane cannot corrupt mapping for unrelated lanes.
- Debug override is lifecycle-gated and audited.
- Manual training can issue one step at a time but cannot force `DATA_READY` without pass evidence.
- Lite retraining must list which previous results remain valid and why.
- Capture of data payload is disabled by default; status and error metadata remain available.

## Verification Matrix

| area | positive tests | negative/fault tests | required evidence |
|---|---|---|---|
| TX/RX mapping | every legal lane count/map/reversal | duplicate/out-of-range map, mid-traffic update | scoreboard proves round-trip identity |
| PRBS | seed/load/lock for every lane | zero seed, phase mismatch, single/multi-bit corruption | expected sequence and error counts |
| repair | 1 or profile-legal spare remap | no spare, double assignment, clock IO failure | active map and retrain trace |
| training | full/simplified/profile sequence | timeout each step, fail each lane, retry exhaustion | state/step/lane coverage |
| calibration | command/done/result handshake | late done, duplicate done, invalid code, range overflow | protocol assertions |
| sideband/CPIF | every supported opcode/event | unknown opcode, lost ACK, duplicate request | timeout/idempotency checks |
| CDC/RDC | all declared crossings | reset deassert during event, reconvergence skew | structural report plus assertions |
| low power | U1/U2 entry/exit and retrain | gated EventClk, stale epoch, data during quiesce | lifecycle trace |

Assertions include:

```text
ACTIVE -> data_ready && profile_match && required_lane_mask_ready
profile_commit -> !normal_traffic_active
mapping_version changes -> training_epoch changes
TX normal item -> RX reconstruction equals original after inverse mapping
unsupported sideband opcode -> no active configuration change
training timeout -> eventually ERROR or bounded retry
reset release in each domain -> synchronized release only
Link CRC/ECC state is not modified by PHY PRBS checker
```

## Timing and Physical Evidence Boundary

PDF p.98-p.99 gives an illustrative timing failure and a 1 GHz closure result. Do not reuse its root cause or numerical closure claim. A valid project diagnosis requires:

- exact launch/capture clocks and generated-clock definitions;
- setup and hold path reports at the actual violating PVT/OCV views;
- clock latency/skew and data path cell/net delay split;
- RC corner and propagated-clock status;
- before/after netlist, constraints and ECO diff;
- post-route STA and, where required, SDF simulation.

Slow-corner combinational depth is normally a setup concern; hold behavior depends strongly on minimum data delay and clock skew. Replacing with LVT cells can improve setup but can worsen hold. Therefore the course case remains `background`, not a signoff recipe.

## Requirements

- `REQ-HIPI-LPHY-001`: TX/RX transform maps shall be versioned, validated and atomically committed only in a quiescent training epoch.
- `REQ-HIPI-LPHY-002`: RX shall implement the exact inverse of the active TX logical mapping for the corresponding direction.
- `REQ-HIPI-LPHY-003`: Logic PHY Data Check shall remain distinct from Data Link CRC/ECC ownership.
- `REQ-HIPI-LPHY-004`: Training completion shall require per-step and per-lane pass evidence; software cannot directly force completion.
- `REQ-HIPI-LPHY-005`: Calibration command/status crossings shall use explicit CDC-safe transactions with bounded timeout.
- `REQ-HIPI-LPHY-006`: PAM3/PAM4 capability shall remain disabled and unadvertised in Phase A unless the architecture authority is revised.

## Signoff Evidence

- Frozen P4 or P5 package/PHY profile and lane/bump map.
- Executable TX/RX mapping reference model and fault-injection regression.
- Training/sideband behavioral model with timeout, retry and degraded-mode coverage.
- CDC/RDC structural evidence and reset release assertions.
- Synthesis/STA evidence for wide reorder/deskew paths and generated clocks.
- EPHY/SI/PI evidence for any electrical, BER, eye or calibration claim.
