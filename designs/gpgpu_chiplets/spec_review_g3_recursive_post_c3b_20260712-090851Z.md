# G3 Recursive Ruthless Spec-Review — post-C3B (independent)

- **Design:** gpgpu_chiplets
- **Stamp (UTC):** 20260712-090851Z
- **Role:** ruthless / independent
- **Scope:** read-only; artifact-only. No spec edits, no residual, no handoff open/close, no auto-retry.
- **Inheritance:** NONE. C1/C2/C3A/C3B `CLOSED`/`GREEN`/reference-model conclusions were NOT trusted; every claim re-derived from live files.
- **ready-for-rtl:** remains CLOSED regardless of verdict (stop at G3 user gate).

---

## 0. What was actually read / actually run

**Read (recursive, live):** 67 arch_spec files, 116 MAS markdown (18×~6 + datapath/fsm/interfaces subdirs), 8 interface YAMLs, 1 RDL, mas.json, address_map.yaml, all 4 SYS ppa/OI/threat/abi files touched below, the C2/C3A/C3B artifacts, `.handoff/handoff_log.jsonl` (+ closed/), frozen `rtl/gpgpu/**` + `rtl/dram/**` git status.

**Machine checks actually executed by the reviewer (not inherited):**

| Check | Method | Result |
|---|---|---|
| mas.json JSON validity | python json.load | OK, 18 modules |
| Nix self-hash | independent recompute (blank-field, indent=2, ascii, +\n) | **MATCH** `c0a205a7…cb17` |
| Freshness | `verify_mas_outputs.py --mas-path` | **ok=True checked=124 drift=0 missing=0** |
| RDL parse+elaborate | systemrdl-compiler **1.32.2** | **ELABORATE OK, 88 fields, 88 regs** |
| RDL address uniqueness | flatten + alias scan | **88/88 unique**, 0x40000000–0x40004020, no dup |
| RDL sw/hw combos | property walk | 53 HW-writable fields, **all `we=False`** |
| Scoreboard bit-sum | field re-add 1+6+16+3+1+1 | **=28 ✓** (matches datapath/DFT) |
| CRC9 golden vectors | independent recompute, **64 conventions × 14 polys** | **V1 ✓, V2–V5 NOT reproducible** (see H-01) |
| Drain worst-case | dimensional re-derivation w/ serial B/R egress | **1032 under-bounds ~1048–1052** (see H-03) |
| Frozen RTL diff | git status rtl/gpgpu rtl/dram | **empty (clean)** |
| Handoff state | tail handoff_log | ready-for-rtl **CLOSED** (correct) |

Machine layer is green on all *structural* axes. **Machine green does NOT override the semantic failures below** (per directive §6).

---

## 1. Severity summary

| Severity | Count | IDs |
|---|---|---|
| CRITICAL | 0 | — |
| HIGH | 3 | H-01 CRC golden vectors non-reproducible · H-02 control-plane address under-decode/alias · H-03 M09/M12 drain bound omits serial B/R egress |
| MEDIUM | 4 | M-01 RDL `we=False` vs strobed/latched CSR writes · M-02 M06 duplicate `owner_o` port · M-03 mailbox second-event contract implicit · M-04 M02 alive_recover clock-dead terminal gap (disclosed, not closed) |
| LOW | 3 | L-01 RESULT_BYTES in completion ABI is host-managed (never device-written) · L-02 M07 watchdog constant drift (256 vs 256) doc echo · L-03 CRC "residue" wording in verification.md line 23 |

**Gates:**
- **Harness gate** `critical==0 && high<=2`: **FAIL** (high=3).
- **Strict zero-HIGH gate** `critical==0 && high==0`: **FAIL** (high=3).

Both gates fail on the same 3 HIGH findings. No `ready-for-rtl`.

---

## 2. HIGH findings

### H-01 — HIPI CRC9 golden vectors V2–V5 are not reproducible from the documented convention
- **Severity:** HIGH (candidate CRITICAL — see caveat)
- **Files:**
  - `mas/M11_hipi_endpoint/FSM.md:115-119` (V1..V5 golden values)
  - `mas/M11_hipi_endpoint/tasks.md:24` (`CRC9_POLY=0x119`, covers 389 bits)
  - `mas/interfaces/hipi_external_paif_flit.yaml:87` (poly 0x119, residue tail[8:0], "MSB-first")
  - `mas/M11_hipi_endpoint/verification.md:120` (RVB-05: TX/RX param registers identical)
- **Two conflicting implementations:**
  1. **Stated convention:** CRC9, poly `0x119`, init 0, no reflection, XorOut 0, MSB-first over the 389-bit field `header[4:0]+sequence[15:0]+user_payload[367:0]`, residue in `tail[8:0]`.
  2. **Golden vectors:** V2=0x03B, V3=0x1D3, V4=0x107, V5=0x167.
  These two cannot both be true. Independent recompute under the stated convention yields **V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F** — none match. I swept **64 interpretations** (header/seq MSB|LSB, payload 367-first|0-first, init 0|0x1FF, RefOut off|on, XorOut 0|0x1FF) **× 14 candidate polynomials** (0x119 and reflected/alternate forms) in both MSB-first and LSB-first shift-register topologies. **Zero** reproduce V2–V5. V1 matches only because an all-zero message yields 0 under every linear CRC with init 0.
  - Strongest proof: **V4** depends only on 21 non-zero-position bits (header 0b10101 + seq 0xFFFF) over an all-zero payload — bit-order of the payload is irrelevant — and still no convention produces 0x107.
- **Impact:** An implementer coding TX/RX to the *written* convention computes 0x18C for V2 and the RX (direct recompute + compare to `tail[8:0]`, per `tasks.md:58`) rejects every non-trivial frame → per-Flit CRC_NACK → ARQ replay exhaustion (3 attempts) → DRAIN → LINK_DOWN → FATAL. HIPI never carries live traffic. If instead the vectors are authoritative, the written convention (poly/bit-order/init) is wrong. Either way the spec is internally inconsistent on the one contract that gates the entire off-die link. This is the C3B "deleted clean-check, RX uses direct recompute" surface — the *direct* path is now the sole RX rule, so the golden vectors are load-bearing.
- **Caveat (why HIGH not CRITICAL):** the vectors *may* have been produced by an unrecorded generator convention I did not enumerate (e.g. an exotic field composition, byte-reflection, or a non-0x119 internal poly). The finding is a proven **inconsistency between the two recorded artifacts**, not proof the vectors are wrong. If the author supplies the exact generator and it disagrees with the prose, this escalates to CRITICAL.
- **Minimal fix:** publish the exact reference generator (a few lines of the CRC routine) alongside the vectors; make TX, RX, and the golden table cite that one routine; regenerate V2–V5 from it (or correct the prose poly/bit-order/init to match). Add `assert_m11_crc9_golden_vectors_match_generator` binding the table to the routine.

### H-02 — Control-plane address decode is under-specified: `addr[15:12]` only, aperture prefix qualified nowhere → aliasing
- **Severity:** HIGH
- **Files:**
  - `mas/M07_axil_ctrl_fabric_1m2s/MAS.md:40-62,80-83` (decode key = `addr[15:12]`; "addr[31:24] is NO LONGER a decode input"; M07 "sees the full system PA … slices addr[15:12]")
  - `mas/M07_axil_ctrl_fabric_1m2s/datapath.md:19-24` ("the 0x4000_0000 aperture BASE is consumed upstream at the address_map / M06 ingress level")
  - `mas/M06_ctrl_ingress_mux/MAS.md:15-46` (M06 is an owner-switch mux; **no address decode / no range-check port or logic**)
  - `arch_spec/ID/address_map.yaml:96-104` (`reserved_default_deny` 0x40005000–0xFFFF… `deny_all`; rule `all_regions_non_overlapping`)
- **Two conflicting implementations:**
  1. **address_map.yaml + RDL:** full 32-bit (64-bit PA) map; each window a unique `0x4000_Xxxx`; everything ≥0x40005000 and everything outside the aperture is `default_deny` / DECERR; regions "non-overlapping."
  2. **M07 MAS/datapath:** decode is **only** `addr[15:12]` (4 bits). `addr[31:16]`, `addr[11:0]`, and the 64→32 truncation are decoded/qualified by **no module** — M07 explicitly delegates the `0x4000` prefix to "M06 ingress," but M06's MAS contains no such decode. So `0x0000_1000`, `0x4001_1000`, `0xDEAD_1000`, and (post-truncation) `0x1_4000_1000` all satisfy `addr[15:12]==0x1` and route to M08 launch_shadow; the `reserved_default_deny` region and "non-overlapping" guarantee are not enforced anywhere in the control fabric.
- **Impact:** The control plane is reachable by external agents (HIPI control master via M13, JTAG via M16 — see M06 port table). Under-decode means the launch/DOORBELL and CSR windows alias across every 64 KiB stride and across the out-of-aperture space, defeating `static_default_deny` and the SYS-008 firewall intent for the CSR aperture. A malformed or hostile 32-bit address hits a live slave instead of a deterministic DECERR+first-fault. Directly contradicts the directive's "verify full address range, not just addr[15:12]; illegal alias; 32/64-bit truncation."
- **Minimal fix:** specify, in M07 MAS §2.1 (or M06), the full-decode contract: qualify `awaddr[31:16]==0x4000` (and `araddr`) AND `awaddr[11:0]` within each 4 KiB window before slave-select; on any bit outside the aperture → M07-local DECERR + first-fault. State the AXI-Lite `AddrWidth=32` truncation rule explicitly (upper PA bits dropped at M06 ingress *with* an out-of-range DECERR, not silently). Add `assert_m07_full_prefix_qualified` and `assert_m07_out_of_aperture_decerr`.

### H-03 — M09/M12 drain bound (1032) omits the serial B/R egress term for simultaneous slot-timeout
- **Severity:** HIGH
- **Files:**
  - `mas/M09_gpgpu_mem_cdc_bridge/FSM.md:46-61` and `mas/M12_hipi_mem_cdc_bridge/FSM.md:47-64` (`1024 + 4 + 4 = 1032`; contention term = "≤(4−1) rival grants ×1c + 1c = 4c")
  - `mas/M09_.../verification.md:24-25`, `mas/M12_.../FSM.md:98-99` (assert `drain_timeout_fatal_1032`)
- **Conflicting implementations:**
  1. **Derivation:** treats the 24 outstanding transactions as draining fully **in parallel**, so drain time = MAX single-slot lifetime (1024) + M10 RR channel contention (4, bounded by 2 masters × {AW,AR}=4 grant points) + CDC round-trip (4) = 1032. The contention term is derived **only for AW/AR accept**, not for response egress.
  2. **Directive's worst case (and the AXI reality):** the M10 per-slot service-timeout can expire for up to **24 slots in (or near) the same cycle**, each producing a synthetic B/R terminal, but the **B and R terminals egress serially** (one BID/RID retire per channel per cycle) into the bridge return path. The last of 24 near-simultaneous terminals is not observed as "no outstanding B/R" until ≈1024 + (24−1) ≈ **1047**, +4 CDC ≈ **1051**. The 1032 threshold trips **EPOCH_FATAL first**.
- **Impact:** A legitimate max-load epoch handoff (scoreboard full, downstream momentarily stalled to the service-timeout edge) is forced into `EPOCH_FATAL` (poison + stale-drop + cold-POR-only terminal) even though a normal drain would have completed ~20 cycles later. This is an availability defect (spurious unrecoverable fatal), and the bound is the exact quantity the directive asked to re-derive "considering 24 slot timeouts possibly expiring same-cycle but B/R terminal only serial." The `4c` contention term covers arbiter *accept* serialization, not *response* serialization — the serial-egress term is simply missing.
- **Reachability caveat:** requires all (or most) of 24 slots at the service-timeout edge simultaneously with the epoch handoff landing in that window — adversarial but reachable under sustained max load + downstream backpressure; the whole point of the bound is to survive exactly that corner.
- **Minimal fix:** add the response-serialization term: `DRAIN_TIMEOUT = 1024 + RESPONSE_EGRESS_SERIALIZATION(≈ OS_BUDGET−1 = 23) + CHANNEL_CONTENTION(4) + CDC(4)` ≈ **1055** (round to a frozen constant, e.g. 1056), and re-derive M09 and M12 identically. Rename the asserts/constants. If 1032 is intentionally a hard budget that *should* fatal on 24-way simultaneous timeout, state that as an explicit design decision with the availability trade-off documented — do not leave it as an unstated omission.

---

## 3. MEDIUM findings

### M-01 — RDL declares all 53 HW-writable fields `we=False`, but M05 CSR semantics are strobed / latched / sticky (not continuous-assign)
- **Files:** `arch_spec/REG/system_registers.rdl` (COMPLETION_* / FIRST_FAULT_* / BUFFER_OWNERSHIP fields, `hw=w`/`hw=rw`, no `we`); `mas/M05_system_csr/FSM.md:172` ("write COMPLETION_SEQUENCE/CODE/INST_CNT_0/1/CYCLE_CNT (hw we); set COMPLETION_VALID=1 (latched)").
- **Conflict:** elaboration shows every HW-writable field has `we=False` → a straight RDL generator emits a **continuous** `field_q <= hw_in` with no write-enable. But M05's FSM writes those fields **only on the `m08_completion_ack` mailbox strobe** and holds `COMPLETION_VALID` **latched-1** until host ACK. The strobe/latch/sticky behavior is not expressible from the RDL as written; it lives in M05 hand-RTL outside the regblock.
- **Impact:** contradicts the standing claim that `system_registers.rdl` is "the SOLE generatable source." The RDL *elaborates* clean (H-nothing there) but is not *faithfully generatable* for these fields — an implementer must know to add `we`/next-value plumbing the RDL doesn't declare. Directive §2 explicitly: "check HW-driven field has a generatable write-enable/next-value interface, not just `hw=w`."
- **Minimal fix:** add `we` (or `hwset`/`hwclr`/`swmod`-style) properties to the completion/fault fields so the strobe and latch are RDL-expressed, OR state explicitly in the RDL header + M05 MAS that these fields are "external"/M05-owned next-value (`sw` view generatable; `hw` update in M05 datapath) and are intentionally NOT continuous-assign — so no generator silently produces wrong RTL.

### M-02 — M06 declares `owner_o` twice with conflicting widths
- **File:** `mas/M06_ctrl_ingress_mux/MAS.md:23` (`owner_o[1:0]`, 2-bit) and `:27` (`owner_o[2:0]`, 3-bit, "Round B widens to 3-bit").
- **Conflict:** two port rows, same name, widths 2 vs 3. A generator/linter sees a duplicate port declaration (elaboration error) or silently takes one.
- **Impact:** ambiguous port list at the top boundary M06→M05; RTL won't elaborate cleanly until resolved.
- **Minimal fix:** delete the stale `owner_o[1:0]` row (line 23); keep the 3-bit row and note `[1:0]` legacy encoding inline.

### M-03 — M05 completion mailbox has no explicit second-event contract (relies on implicit single-in-flight)
- **Files:** `mas/M05_system_csr/MAS.md:38-49` (single req/ack + single payload register per event class); `mas/M05_system_csr/FSM.md:171-175` (linear HOST→DEVICE→RESULT_READY→HOST).
- **Conflict:** M08 holds `req` high + payload stable until `ack` (good — no loss for one outstanding). But the ownership FSM has **no transition** for `m08_launch_accept_req` while state≠HOST_OWNED, nor for a second `completion_req` while a completion is un-ACKed. Behavior is implied to be "M08 stalls (holds req)," which is safe *iff* BUFFER_OWNERSHIP truly forbids a second in-flight launch — but that coupling is not stated as a mailbox invariant.
- **Impact:** correctness rests on an unstated invariant (single launch in flight). If M08 ever accepts a second launch before M05 drains the first, the mailbox stalls M08 (back-pressuring the GPU accept path) or, worse, a reader assumes coalescing and drops an event. Directive §2 explicitly: "two req/ack mailboxes … second event before first ack → lose event or overwrite payload?"
- **Minimal fix:** state the invariant in M05 §11 / M08: "at most one un-ACKed event per class; M08 MUST NOT assert a second `*_req` (new payload) until the prior `*_ack`; enforced by BUFFER_OWNERSHIP single-in-flight." Add `assert_m05_mailbox_no_second_req_before_ack` and `assert_m08_single_launch_in_flight`.

### M-04 — M02 `alive_recover` local terminal cannot latch when the domain clock is truly dead (disclosed, not closed)
- **File:** `mas/M02_clock_reset_manager/FSM.md:57-62,72` (honest "clock-dead asymmetry" note: `alive_unrecoverable_fatal_o[d]` is clocked by the possibly-dead domain; if the clock never returns, the latch cannot set; M03 C-04 watchdog is the sole backstop).
- **Assessment:** this is **disclosed** and the belt-and-suspenders M03 C-04 path exists — so it is NOT a silent hole. But the directive asked specifically "when M02 clock dies, does the local fatal actually latch?" — and the honest answer in-spec is "not for the truly-dead sub-case." Two of three arcs (order_blocked, fault_during_drain) latch reliably; alive_recover does not.
- **Impact:** for a permanently-dead domain clock, local observability at M02 is not achievable; the system depends entirely on M03 C-04 (clk_sys) escalating to LOCKED_FAIL_STOP. Acceptable *if* M03 C-04 is guaranteed on an always-on clock, which should be asserted.
- **Minimal fix:** either (a) clock the `alive_unrecoverable_fatal_o[d]` latch from an always-on domain (clk_sys/ref) rather than the monitored domain, closing the asymmetry, or (b) explicitly bless the M03 C-04 backstop as the contract for the clock-dead sub-case with an assertion that C-04's clock is always-on. Currently (b) is implied, not asserted.

---

## 4. LOW findings

- **L-01** — `arch_spec/SYS/host_runtime_abi.md:72` lists `result_bytes` as a `completion_record` field, but `arch_spec/REG/system_registers.rdl:112,244` + `mas/M05_system_csr/datapath.md:60` + `FSM.md:181` make RESULT_BYTES `sw=rw` host-managed with **NO HW source** (device never writes it). So the "completion record" the host reads back contains one field the device never populates — it echoes the host's own prior write. Not a bug (it is deliberately host-managed), but the ABI doc implies a device-produced value. **Fix:** annotate `result_bytes` in host_runtime_abi.md as host-managed / not-device-written (pre-agreed buffer size), so runtime authors don't wait for a device update that never comes.
- **L-02** — M07 watchdog constant appears as "256 cycles" in MAS.md:69 and tasks.md:15 while M06 drain uses 64 and M10 uses 1024/256 — no conflict, but no single frozen table of control-plane timeout constants exists; a reader must gather them per-file. **Fix:** one constants table in M07 (or address_map) listing every control-plane watchdog/timeout with its owning module.
- **L-03** — `mas/M11_hipi_endpoint/verification.md:23` still uses the word "residue" ("the 9-bit residue lives in tail[8:0]") which is correct for "the CRC value stored in the tail," but given C3B deleted the *residue-after-append clean-check*, the surviving "residue" wording risks being misread as the withdrawn clean-check. **Fix:** reword to "the 9-bit CRC value" to avoid collision with the withdrawn concept.

---

## 5. Cross-cutting confirmations (independently re-verified, NOT inherited)

- **Scoreboard = 28 bit** — re-added field widths 1+6+16+3+1+1: **correct**, consistent across `M10 datapath.md:56-57`, DFT, verification. No 25/26 leakage into active text (only tombstones).
- **M10 fairness** — is a forbidden-state SAFETY property with **no `eventually`** (`verification.md:114`); correctly labeled a TARGET with **OI-M10-ARB-BSV-01 open** and the reference model explicitly "spec-consistency evidence only, NOT an RTL formal proof." Honest. (I did not re-run a BFS; the *classification* is correct and the obligation is open, which is the right state.)
- **drain formula tombstones** — 1860 / 7428 appear ONLY inside `WITHDRAWN`/`dimensionally wrong` provenance blocks (`M09/M12 FSM.md`), never as active constants. Active value is 1032 everywhere — but see **H-03** (1032 itself is under-derived).
- **CRC clean-check** — the residue-after-append clean-check is deleted; RX rule is direct recompute over 389 bits (`tasks.md:58`). Correct direction — but see **H-01** (the golden vectors that the direct recompute must match are non-reproducible).
- **M14/M15 refresh-collision** — symmetric **SLVERR+poison** both directions; M14 §3 row 51 (`FSM.md:51`) correctly synced to SLVERR (the C3B cross-module reconciliation landed); DECERR reserved for decode-miss. Consistent.
- **M15 tRFC=32** — correctly flagged Phase-A placeholder gated by OI-MEM-006; not closed on the placeholder. Honest.
- **M18 fatal clear** — exactly two exits (cold-POR + operator `fpp_clear_fatal_i` gated by lifecycle≠LOCKED, audit-logged to M05); the prior "SOLE exit" contradiction is withdrawn. Consistent.
- **M11 link_epoch** — M11-owned (`tasks.md:32`), distinct from M02 `current_epoch`; LINK_DOWN timer 8192 clk_hipi with CDC-11 explicit 2FF for clk_sb→clk_hipi single-bit; `phy_lanes_trained_i`/`phy_retrain_done_i` added. Consistent (CDC crossing is single-bit, no multi-bit hazard).
- **Nix self-hash + freshness + frozen RTL** — all independently green (see §0). Frozen `rtl/gpgpu/**` + `rtl/dram/**`: zero git diff.
- **OI ledger** — RTL-affecting items (M02 PLL wrapper interface, M14 refresh/scrub/throttle constants, M12 FIFO Option-A) are correctly `freeze-or-block@G4` / FROZEN with prior bogus `proof_of_no_rtl_impact` withdrawn. No bare TBD masquerading as closed on an RTL-affecting item. Good.

---

## 6. Verdict

- **CRITICAL = 0, HIGH = 3, MEDIUM = 4, LOW = 3.**
- **Harness gate (crit==0 && high≤2): FAIL.**
- **Strict zero-HIGH gate (crit==0 && high==0): FAIL.**
- The three HIGH findings are all *semantic* and all landed on surfaces the directive named as primary attack targets (CRC vectors, full-address decode, drain worst-case with serial B/R egress). The machine layer is fully green, which is exactly the "machine green ≠ semantic pass" condition the directive warned about.

**ready-for-rtl: NOT opened. Stopped at G3 user gate.**

Per the spec-review iteration policy (pause and ask before any retry; no auto-iterate), I am not starting a fix round. Recommended next step is a **directed fix round (C3C)** scoped to H-01/H-02/H-03 + the four MEDIUMs, followed by a fresh independent strict re-review. H-01 should carry a CRITICAL-escalation flag until the CRC generator is produced and reconciled. Only after a strict re-review passes (CRITICAL==0 && HIGH==0) and you separately authorize the handoff should `ready-for-rtl` open.
