# CBB v2 Module Contract Matrix

## Reading Rule

This matrix summarizes the checked-in implementation. The linked `wiki/cbb`
note explains the reusable pattern; the RTL defines local observable behavior;
the MAS freezes instance parameters and system policy.

## CDC and Reset

| module | key parameters | latency/throughput | reset and CDC contract | executable evidence |
|---|---|---|---|---|
| `cbb_sync_2ff` | `Width>0`, `Stages>=2`, `ResetValue` | `Stages` destination cycles; level/Gray only | async assert on destination reset; every bit uses one chain; correlated bus use forbidden | req/ack, async FIFO, flow-control regressions |
| `cbb_reset_sync` | `Stages>=2` | async assert, `Stages`-cycle synchronous release | input is asynchronous reset request; output is destination-domain reset | flow-control reset-release test |
| `cbb_pulse_toggle_sync` | `SyncStages>=2` | multiple source/destination cycles; next pulse must not overrun | source event toggles state; both domains reset before traffic | exactly-one destination pulse test |
| `cbb_req_ack_sync` | `DataWidth>0`, `SyncStages>=2` | one outstanding; four-phase round trip | request and ack use 2FF chains; payload is held stable, not synchronized per bit | busy, bundled-data stability, ack pulse, second-transaction tests |
| `cbb_reset_domain_controller` | `NumDomains>0`, `MinAssertCycles>0`, `DrainTimeoutCycles>0` | per-domain FSM | `Drain` leaves domain running but marks controller busy; timeout/clock loss enters asserted reset and logs forced cause | POR, hold, software cause, drain timeout, forced cause, clock-loss tests |

`cbb_req_ack_sync` does not guarantee exactly-once behavior across an
independent reset of only one side. The allowed reset epoch is coordinated
source and destination reset, followed by idle observation before new traffic.

## Buffers, Arbitration and Accounting

| module | capacity/selection | important behavior | illegal or unsupported case | executable evidence |
|---|---|---|---|---|
| `cbb_sync_fifo` | `Depth>0`, non-power-of-two supported | fall-through read data, simultaneous full read/write, explicit count | memory contents are not reset | fill/full/blocked-write/replacement/drain/clear |
| `cbb_async_fifo_gray` | power-of-two `Depth>=2` | Gray pointers cross domains; independent ready/valid | independent one-sided reset during traffic; arbitrary non-power-of-two depth | full, blocked write, pointer synchronization, ordered drain |
| `cbb_skid_buffer` | one retained item | pass-through when unstalled; retains output under backpressure | not a multi-entry queue | pass-through, capture and release |
| `cbb_stream_register` | one retained item | current implementation is the skid-buffer contract | does not cut the combinational ready path | retained-data test |
| `cbb_fixed_priority_arbiter` | `NumReq>0`, low/high index mode | masked one-hot grant | starvation is possible by design | low/high priority and mask tests |
| `cbb_round_robin_arbiter` | `NumReq>0` | pointer advances only on `consume_i && grant_valid_o` | fairness assumes persistent legal requests and eventual consume | rotation, hold-without-consume, mask skip |
| `cbb_credit_scoreboard` | `MaxOutstanding>0`, sufficient `IdWidth` | tracks active IDs and sticky protocol error | duplicate alloc, unknown free, illegal ID; same-cycle replacement is not supported | allocation, duplicate detection, sticky error clear |

## Interconnect

| module | policy | ordering/backpressure | non-goals | executable evidence |
|---|---|---|---|---|
| `cbb_stream_mux` | explicit `sel_i`; invalid selection raises live error | selected input alone receives ready; source must hold selection/data under stall | no arbitration, ID, burst or packet semantics | selection, stall, invalid selection |
| `cbb_stream_demux` | explicit `route_i`; invalid route raises live error | exactly one legal output gets valid; source must hold route/data under stall | no multicast or broadcast | route, stall, invalid route |
| `cbb_axi_lite_register_slice` | one outstanding read and one outstanding write; drain-then-block decouple | AW/W captured in either order, joined before issue; B after both downstream handshakes; R only after AR | no AXI4 burst/ID, width conversion, interconnect, immediate-error decouple or coherency | AW-before-W, W-before-AW, independent downstream handshakes, B/R stability, partial-write drain, decouple error |

The AXI4-Lite module accepts only 32-bit or 64-bit data widths, matching the
selected AXI4-Lite subset. Throughput is intentionally lower than a fully
pipelined slice because the module serializes each read and write transaction.

## Memory and Integrity

| module | key parameters | behavior | non-goals | executable evidence |
|---|---|---|---|---|
| `cbb_sram_1p` | byte-multiple `DataWidth`, `Depth>0` | word address, byte writes, one-cycle read, invalid-address pulse, control-only reset | no macro mapping, array clear, 2P collision policy, ECC or scrub | full write/read, lane update, zero-BE no-op, invalid address |
| `cbb_parity_codec` | `DataWidth>0`, even/odd mode | combinational parity generation and mismatch detection | no correction, logging, poison or scrub | clean parity and injected parity error |
| `cbb_secded_codec` | `DataWidth>=2`, derived parity width | extended-Hamming encode/check, one-bit correction, two-bit detection, poison on uncorrectable | no guarantee for 3+ errors; no address/log/counter/scrub controller | clean round trip, every single codeword bit, every two-bit pair, overall parity bit |

For `DataWidth=32`, SECDED uses six Hamming parity bits plus one overall parity
bit. The test exhaustively checks 39 single-bit locations and all 741 two-bit
location pairs for the selected unit configuration.

## Verification/Maturity Summary

| family | lint | bindable SVA | Verilator+C++ | CDC/formal/synth status |
|---|---|---|---|---|
| CDC/reset | pass | yes | pass | structural CDC/RDC and liveness proof pending |
| FIFO/buffer | pass | yes | pass | async FIFO CDC constraints and synthesis pending |
| arbiter/scoreboard | pass | yes | pass | bounded fairness/formal pending |
| stream routing | pass | integration SVA available | pass | integration loop/timing review pending |
| AXI4-Lite | pass | yes | pass | protocol VIP/project integration pending |
| SRAM/integrity | pass | yes | pass | macro equivalence, RAS and physical mapping pending |

No row in this matrix is a final signoff claim. `generated/test_report.json` is
the machine-readable source for the latest run result and coverage values.
