# CBB Source Provenance and Adaptation

## Method

The v2 library was designed from local project contracts and checked against
primary standards, current vendor documentation, and maintained open-hardware
repositories. No upstream RTL was copied into this directory. External source
code was used to evaluate module taxonomy, interfaces, verification culture,
and known implementation hazards; the local RTL is project-owned behaviorally
independent code.

Access date for all web sources below: 2026-07-11.

## Primary and Maintained Sources

| source | authority/use | local adaptation | limitation |
|---|---|---|---|
| Arm, *AMBA AXI and ACE Protocol Specification*, ARM IHI 0022H, A3.2.1, A3.3, B1.1 | normative AXI handshake, channel dependency and AXI4-Lite subset | independent AW/W capture, stable VALID payloads, B only after AW+W, 32/64-bit data-width check | local module is not certified AXI compliance and is not full AXI4 |
| OpenTitan lowRISC Hardware Primitives | maintained open-silicon primitive architecture | fixed module/port contracts; separation of technology-independent RTL from technology-dependent mapping | OpenTitan-specific security/integration behavior is not inherited |
| OpenTitan Reset Manager specification and theory of operation | maintained reset topology, cause capture and synchronized output practice | POR dominance, per-domain reset requests, sticky causes, clock-ready/hold behavior | local controller is intentionally much smaller and has no OpenTitan power/security state |
| OpenTitan SRAM controller and primitive documentation | maintained memory wrapper/integrity methodology | explicit wrapper boundary, no array-reset assumption, SECDED vocabulary | no scrambling, keying, secure wipe or OpenTitan TL-UL behavior is implemented |
| PULP Platform `common_cells` | maintained reusable SystemVerilog module inventory | CDC, reset, stream, arbiter, counter, ECC and routing family coverage cross-check | no source file copied; PULP interfaces and dependency stack are not imported |
| PULP Platform `axi` | maintained open-source AXI component library | cross-check for channel-wise buffering and protocol-specific wrapper separation | does not replace Arm normative protocol rules |
| lowRISC Verilog Coding Style Guide | maintained implementation/style guidance | one primary new module per file, explicit resets, `_i/_o/_ni`, `always_ff/always_comb` | frozen imported RTL is not reformatted |
| Verilator 5.050 User Guide, C++ execution and coverage tools | official tool behavior | C++ model loop, independent test executables, `coverage.dat`, merged report and input hashes | coverage-enabled bound SVA currently triggers a Verilator internal error |
| AMD UG912 2026.1 `ASYNC_REG` | current vendor synchronizer-recognition/placement guidance | confirms explicit synchronizer-chain intent and physical proximity rationale | FPGA property is not an ASAP7/Cadence signoff constraint |
| Altera Quartus Prime Pro 25.1 metastability guidance | current vendor MTBF/synchronizer-chain methodology | cross-checks no-combinational-logic synchronizer chains and timing-constraint dependence | FPGA reports do not prove ASIC MTBF |
| Cummings, SNUG 2002 asynchronous FIFO paper | established industrial async-FIFO derivation | Gray pointer, full/empty and CDC hazard review | secondary industrial guidance; project CDC tools/constraints remain authoritative |

## Exact Source Locations

- Arm AXI IHI 0022H PDF: `https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf`
  - A3.2.1 states all five channels use VALID/READY, requires stable information until handshake, and forbids combinational interface paths.
  - A3.3 requires AXI4 write response dependency on accepted AW and W.
  - B1.1 defines AXI4-Lite as single-beat, 32-bit or 64-bit, without AXI IDs.
- OpenTitan primitives: `https://opentitan.org/book/hw/ip/prim/index.html`
- OpenTitan reset manager: `https://opentitan.org/book/hw/top_earlgrey/ip_autogen/rstmgr/doc/theory_of_operation.html`
- OpenTitan SRAM controller: `https://opentitan.org/book/hw/ip/sram_ctrl/doc/theory_of_operation.html`
- PULP common cells: `https://github.com/pulp-platform/common_cells`
- PULP AXI: `https://github.com/pulp-platform/axi`
- lowRISC style guide: `https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md`
- Verilator C++ example: `https://verilator.org/guide/latest/example_cc.html`
- Verilator coverage tool: `https://verilator.org/guide/latest/exe_verilator_coverage.html`
- AMD `ASYNC_REG`: `https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG`
- Altera metastability guidance: `https://docs.altera.com/r/docs/683082/25.1/quartus-prime-pro-edition-user-guide/quartus-prime-pro-edition-user-guides`
- Cummings FIFO paper: `https://www.sunburst-design.com/papers/CummingsSNUG2002SJ_FIFO1.pdf`

## Adaptation Decisions

### AXI4-Lite

The local module uses a write-join architecture instead of five unrestricted
independent register slices. This preserves AW/W ordering freedom while keeping
one auditable outstanding write. It is a project complexity decision, not a
claim that Arm requires serialization.

### CDC

The req/ack CBB uses a four-phase level handshake and a source-held payload.
Only the request and acknowledgement levels pass through synchronizers. This is
a bundled-data multi-cycle protocol; it is not per-bit synchronization and
requires instance-specific timing/CDC treatment.

### Reset

The reset controller records causes and performs drain/timeout/hold sequencing,
but it does not directly distribute asynchronous reset. Per-domain reset
synchronizers are mandatory. `StateDrain` intentionally leaves reset released.

### Memory and Integrity

The SRAM wrapper and SECDED codec are separate. This avoids implying that every
inferred memory is protected or that a codec alone implements RAS logging and
scrubbing. A future protected-memory wrapper must state collision, arbitration,
poison, counter, address capture and scrub behavior.

## Source Quality and Uncertainty

- Arm is normative for AXI behavior; local tests are corroborating evidence only.
- OpenTitan and PULP are high-quality maintained implementation references but do not define local architecture.
- FPGA vendor CDC attributes inform intent, not Cadence/ASAP7 constraints or physical closure.
- The Cummings paper is valuable industrial guidance but is not a substitute for current structural CDC analysis.
- Repository default branches are moving targets; future refreshes should capture commit hashes before source-sensitive redesign.
- No source supports claiming final HIPI compliance, ASAP7 timing closure, SRAM macro availability, or silicon-level ECC coverage from these CBBs.
