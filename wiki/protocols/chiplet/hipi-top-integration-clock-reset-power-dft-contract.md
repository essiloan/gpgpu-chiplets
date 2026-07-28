---
title: "HIPI Top Integration Clock Reset Power and DFT Contract"
type: protocol-note
status: reviewed
scope: "Babel/cadence_harness gpgpu_chiplets HIPI top integration"
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md"
  - "local:wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=32-45,85-99"
  - "url:https://docs.amd.com/r/en-US/ug906-vivado-design-analysis/Asynchronous-Reset-Synchronizer"
  - "url:https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG"
  - "url:https://www.intel.com/content/www/us/en/docs/programmable/683068/18-1/metastability-analysis.html"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, synthesis, physical-design, signoff]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "area/verification"
  - "area/physical-design"
  - "concept/hipi"
  - "concept/cdc"
  - "concept/rdc"
  - "concept/low-power"
  - "concept/dft"
confidence: high
created: 2026-07-14
updated: 2026-07-14
aliases: [HIPI top integration contract, HIPI clock reset power DFT contract]
---

# HIPI Top Integration Clock Reset Power and DFT Contract

## Purpose

PDF p.32-p.45 和 p.85-p.99 提供模块化、clock gating、STA、CDC、reset、power、DFT 和 timing case。现有 wiki 只保留了摘要，缺少决定 `traffic_enabled` 的系统顺序和证据门槛。本文定义 project-level integration contract，不定义 GB/T 46280 的协议字段，也不宣称物理签核完成。

## Integration Context

```text
Always-on management/reset/power controller
  -> clock and reset distribution
  -> HIPI sideband / CPIF event keepalive
  -> HIPI Controller (protocol + link)
  -> Logic PHY / EPHY control
  -> local AXI adapters and targets
  -> RAS/debug/DFT
```

Top-level integration must preserve these independent gates:

```text
domain_reset_released
clock_stable
power_good_and_isolation_released
profile_committed
sideband_ready
ephy_ready
training_passed
link_ready
security_policy_ready
traffic_enabled
```

No single `link_up` bit may silently collapse all conditions without diagnostic visibility.

## Clock Domain Inventory

MAS must list every clock with source, nominal range, relationship, gating, reset and owner. Candidate domains from the courseware include:

| domain | purpose | likely relationship | keepalive rule |
|---|---|---|---|
| always-on/config | POR, power/reset, profile CSR, fatal status | independent or root-derived | never gated while recovery is required |
| AXI/user | host/local fabric transactions | PLL/divider-derived | can gate only after outstanding drain |
| protocol/link | Packet/Flit/Credit/ARQ | may be related to CPIF or independent | active through link data operation |
| CPIF Event | LINK-PHY command/status | profile-defined | remains active when data clocks are gated if events must complete |
| sideband | cross-Die management/training | slow independent/derived | available during bootstrap, low-power and retrain |
| LPHY TX | TX datapath and EPHY interface | generated/forwarded | profile and training controlled |
| LPHY RX | recovered/forwarded receive datapath | potentially asynchronous to TX | never assumed synchronous without constraints |
| debug capture | synchronized trace aggregation | selected implementation clock | capture CDC is explicit |
| scan/test | DFT shift/capture | test-only | isolated from functional assumptions |

PDF p.87 的 `25 MHz -> 2 GHz PLL -> divider` 是课程实例，不是项目频率约束。All frequencies remain MAS-owned parameters until actual clock architecture and timing constraints are frozen.

## Clock Gating Contract

- Use integrated clock-gating cells or synthesis-recognized enables; do not create `clk & enable` RTL gates.
- Clock enable must be stable during the cell's active edge and covered by gating checks.
- Scan/test enable provides an intentional bypass with lifecycle control.
- A data-path clock can gate only after input acceptance stops and outstanding activity reaches the declared quiescent condition.
- Sideband, CPIF Event, reset release and fatal-status clocks cannot be gated by the data-path idle bit if they are needed to exit idle.
- Wake request crosses into the gated domain through an always-on control path.
- Gate latency and restart latency are included in U1/U2/retrain timeout budgets.
- CTS/STA verifies generated clocks after actual ICG insertion; RTL simulation alone is insufficient.

PDF p.37 的 `20%-60%` power reduction is a pedagogical range, not a project power result. Clock gating also consumes area and clock-tree resources; the claim of zero extra area is not accepted.

## Reset Architecture

### Reset Sources

Candidate sources include POR, external reset, software reset, watchdog/fatal reset, link-only reset, PHY-only reset and DFT reset. They must not be combined with an unconstrained combinational tree that can glitch or obscure reset cause.

### Assertion and Release

The preferred project pattern is asynchronous assertion and synchronous release per destination domain, consistent with the courseware p.43/p.89 and official FPGA tool guidance. Requirements:

- One intentional synchronizer chain per reset source/domain relationship unless a reviewed architecture proves multiple release points safe.
- Synchronizer stages have no combinational logic between them and are marked/preserved for implementation analysis.
- Reset deassertion has minimum clock-stable requirements.
- Reset removal/recovery checks are part of STA/RDC.
- Reset fanout buffering is implemented by the physical flow, not hand-built functional RTL trees.
- Domain reset status is synchronized back to always-on management before sequencing the next domain.

### Release Sequence

```text
1. Assert global reset and isolation; disable traffic.
2. Confirm required power-good signals.
3. Start root/always-on clocks and wait for stable/lock indication.
4. Release always-on/config reset synchronously.
5. Initialize profile, reset-cause and fault storage.
6. Release sideband/CPIF Event control reset.
7. Establish sideband handshake and profile/capability match.
8. Release protocol/link and LPHY control resets.
9. Initialize EPHY and execute training.
10. Confirm data_ready, link_ready and security policy.
11. Enable local AXI/HIPI traffic.
```

Any failure holds traffic disabled and records the first failed gate. Software cannot skip required hardware readiness by writing `traffic_enable` early.

## Reset During Outstanding Activity

| reset scope | required precondition | outstanding handling | completion visibility |
|---|---|---|---|
| link-only soft reset | quiesce new HIPI traffic | drain, replay-safe checkpoint, or deterministic cancel | host fault/status and new epoch |
| local AXI adapter reset | stop HIPI issue | return deterministic errors or complete drain before assertion | no orphan B/R response |
| PHY retrain/reset | stop new Flits | freeze committed Packet/ARQ state according to profile | retrain result and pointer reconciliation |
| global/fatal reset | none | invalidate all volatile ownership | reset cause and software recovery contract |

Reset cannot clear only one side of a valid/ready, Credit, ARQ or request/ack transaction without a bilateral recovery rule. Scoreboards and counters must use a reset epoch so late events cannot mutate new state.

## Power Domain Contract

PDF p.90 uses core, IO and PHY power domains as an example. The project power-intent model must define:

| crossing | isolation | level shift | retention/reinit |
|---|---|---|---|
| always-on -> switchable digital | clamp control before source loss | as required | profile/status retention policy |
| digital -> IO/EPHY | safe TX/RX controls before power transition | voltage-specific | reinitialize and retrain |
| IO/EPHY -> digital | clamp unknown analog/status outputs | voltage-specific | discard stale completion events |
| sideband keepalive | remains powered if used for wake | explicit | wake/recovery state retained |

Power sequence:

```text
power-down:
  block new traffic -> drain/cancel -> link low-power handshake
  -> gate data clocks -> assert isolation -> assert local reset -> remove power

power-up:
  apply power -> wait power-good -> start clocks -> release reset synchronously
  -> restore/validate profile -> release isolation -> initialize EPHY
  -> train/reconcile -> enable traffic
```

No document may use the PDF example voltages as this project's UPF values without PDK/library and chip-level power architecture evidence.

## CDC and RDC Contract

### Crossing Classification

| signal class | allowed mechanism |
|---|---|
| single stable level | destination-domain synchronizer |
| pulse/event | req/ack toggle, pulse stretcher with proven ratio, or event FIFO |
| multi-bit configuration | shadow data held stable plus commit handshake |
| data stream | asynchronous FIFO with Gray pointers or proven bridge |
| reset | reviewed async-assert/sync-release structure |
| generated/recovered clock relation | explicit generated-clock constraints or declared asynchronous clock groups |

Rules:

- Synchronizing every bit of a bus independently is prohibited.
- Reconvergent synchronized controls require functional skew analysis.
- CDC attributes assist tools but do not prove protocol correctness.
- RDC analysis includes reset ordering, reset-domain crossings and partial-reset behavior.
- Waivers include path, structure, reason, owner, expiry and verification evidence.
- CPIF data/control, sideband, Credit return, training completion and debug capture are each reviewed separately.

## DFT and Loopback Contract

PDF p.91 lists scan, MBIST, ATPG and Loopback. Integration requirements:

### Scan/ATPG

- Test mode has explicit lifecycle authorization and safe IO behavior.
- ICG bypass/test enable is constrained and verified.
- Asynchronous reset behavior in shift/capture is defined.
- Multi-clock capture procedure and at-speed clock source are documented.
- Analog/EPHY black boxes have test models or explicit exclusions.
- Coverage targets are project signoff criteria with generated reports, not inherited from the PDF's `>99%/>90%` examples.

### MBIST

Candidate memories include Packet/Flit queues, ARQ replay buffer, async FIFO, deskew/reorder storage and debug capture RAM. Each memory has an owner, test mode, repair policy, initialization impact and post-MBIST reset requirement.

### Loopback

- Protocol loopback and remote/PHY loopback have different insertion points and coverage.
- Loopback entry drains normal traffic and freezes profile/mapping.
- Test data cannot escape into production targets.
- Exit performs state cleanup and retraining when required.
- Loopback success is not equivalent to package SI/PI or interoperability certification.

## STA and Constraint Contract

Required clock/constraint artifacts:

- primary and generated clocks with waveform, source and divide/multiply relation;
- asynchronous/exclusive clock groups with rationale;
- I/O delays for CPIF/EPHY/sideband models where applicable;
- clock uncertainty and latency policy;
- recovery/removal and clock-gating checks;
- synchronizer exception policy scoped to actual synchronizer arcs;
- multicycle/false-path exceptions with functional proof and owner;
- max/min delay or bus-skew constraints for source-synchronous interfaces;
- MMMC view list and unconstrained-path report.

PDF p.98-p.99 的 timing case is not accepted as a reusable root-cause recipe. In particular, slow-corner combinational depth primarily threatens setup, while hold depends on minimum data delay and clock skew; LVT replacement can worsen hold. Any local claim requires before/after path reports, propagated-clock status, parasitics, OCV mode and ECO diff.

## Readiness State and Evidence

```yaml
hipi_top_readiness:
  power_good:
  clock_stable:
  reset_released_by_domain: {}
  isolation_released:
  sideband_ready:
  profile_match:
  ephy_ready:
  training_passed:
  link_ready:
  security_policy_ready:
  traffic_enabled:
  blocking_reason:
  reset_cause:
  readiness_epoch:
```

The register model must preserve first failure and current failure separately. Sticky status clears only through an authorized write-one-to-clear or reset policy.

## Verification Matrix

| area | required scenarios |
|---|---|
| clock | each gate entry/exit, wake from gated domain, EventClk keepalive, frequency/profile change |
| reset | every source, every assertion phase, independent domain release, short pulse, reset during outstanding |
| power | isolation ordering, power-good loss, retained/non-retained state, stale completion after power cycle |
| CDC/RDC | all structural crossings, reconvergence, event loss/duplication, reset deassert near clock edge |
| DFT | scan bypass, MBIST ownership, loopback isolation, test-to-functional exit |
| STA | all clocks constrained, no unexplained exceptions, setup/hold/recovery/removal/gating checks |
| lifecycle | illegal early traffic enable, failed profile/training, retrain, fatal reset, host-visible cause |

Assertions:

```text
traffic_enabled -> all readiness gates are true
!domain_reset_released -> no transaction accepted in that domain
isolation_asserted -> switchable-domain outputs are at safe clamp values
data_clock_gated -> required sideband/event wake path remains operational
reset_epoch changes -> stale response/credit/event cannot commit
test_mode -> normal HIPI traffic is blocked
```

## Requirements

- `REQ-HIPI-TOP-001`: Traffic shall remain disabled until power, clock, reset, profile, sideband, EPHY, training, link and security readiness gates pass.
- `REQ-HIPI-TOP-002`: Reset shall assert according to source policy and release synchronously once per destination domain.
- `REQ-HIPI-TOP-003`: Sideband and CPIF Event control needed for wake/recovery shall not be disabled by data-path clock gating.
- `REQ-HIPI-TOP-004`: Reset/power transitions shall define drain, cancel or replay-safe behavior for every outstanding transaction class.
- `REQ-HIPI-TOP-005`: DFT/loopback modes shall be lifecycle-gated and shall not leak test data into functional targets.
- `REQ-HIPI-TOP-006`: Timing closure claims shall include MMMC path reports and constraint provenance; courseware values are not evidence.

## Signoff Gate

Required before claiming integration readiness:

- reviewed clock/reset/power domain table and UPF/intent where applicable;
- CDC/RDC report with zero unexplained critical crossings;
- lint/SVA/formal evidence for sequencing and no stale-epoch commit;
- synthesis and MMMC STA reports including unconstrained-path and exception audit;
- DFT architecture/report or explicit Phase A exclusion;
- Verilator+C++ integration regression for reset, retrain, low-power and fault handling;
- no modification to frozen GPGPU/DRAM cores, with wrapper-only integration evidence.
