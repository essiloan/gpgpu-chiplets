# CBB Release Readiness Checklist

## Scope and Architecture

- [x] Frozen GPGPU and DRAM directories are not modified.
- [x] CBB use is limited to wrapper, adapter, management and verification ownership.
- [x] No alternate D2D protocol, coherency, IOMMU or hidden scheduler is introduced.
- [x] Every implemented module maps to a `wiki/cbb` contract or a documented family specialization.
- [x] Technology-dependent clock gate and memory macro claims are deferred.

## RTL Quality

- [x] Synthesizable file list is deterministic and package order is explicit.
- [x] New modules have parameter legality assertions.
- [x] Reset values, clear behavior, error outputs and backpressure behavior are explicit.
- [x] Verilator 5.050 RTL lint passes.
- [x] SVA file list and bind deck elaborate in lint mode.
- [ ] Cadence lint/checklint passes in the project environment.
- [ ] Negative elaboration jobs prove illegal parameter combinations fail.

## Verification

- [x] Verilator+C++ is used; no cocotb artifact is introduced.
- [x] Ten independent test targets produce per-test logs and coverage files.
- [x] Functional coverage closes at 59/59 points.
- [x] SECDED 32-bit configuration exhaustively checks every one-bit and two-bit codeword corruption.
- [x] Coverage merge is produced by the official `verilator_coverage` tool.
- [ ] Line coverage reaches 100%.
- [ ] Branch coverage reaches at least 95%.
- [ ] Toggle coverage reaches at least 90%.
- [ ] Bound SVA executes in Xcelium/Jasper or a Verilator release without the 5.050 internal error.
- [ ] Formal target proofs are executed and archived.

## CDC/RDC

- [x] Crossing families and reset assumptions are machine-readable.
- [x] Bundled-data req/ack is distinguished from per-bit synchronization.
- [x] Reset controller drain and assertion states are behaviorally tested.
- [ ] MAS provides concrete source/destination clocks, resets and instance paths.
- [ ] Structural CDC/RDC reports recognize synchronizers, Gray pointers and reset synchronizers.
- [ ] Every waiver has exact path, owner, reason, evidence and expiration.
- [ ] Reset-during-traffic behavior is closed for each integrated protocol instance.

## Synthesis and Physical

- [ ] Genus elaboration and synthesis smoke complete with selected parameters.
- [ ] Timing constraints contain no broad wildcard false paths.
- [ ] Async FIFO storage and CDC constraints are reviewed after technology mapping.
- [ ] SRAM wrapper is mapped or explicitly reported as flop/inferred storage.
- [ ] AXI4-Lite control path meets timing with selected hierarchy and fanout.
- [ ] STA/CTS/route/extraction evidence exists for any physical claim.
- [ ] ASAP7 advanced-node license blocker is resolved before physical closure is claimed.

## Release Decision

The v2 baseline can be described as `unit-verified`. It must not be labeled
`ready-for-synth`, `integration-qualified`, or `signoff-qualified` while any
mandatory unchecked item above remains open.
