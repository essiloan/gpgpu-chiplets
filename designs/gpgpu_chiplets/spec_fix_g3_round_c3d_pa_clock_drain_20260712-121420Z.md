---
title: "GPGPU Chiplets — G3 Directed Fix Round C3D (PA / clock / drain / machine-contract closure)"
type: spec-fix
scope: G3_round_c3d_post_c3c_review_closure
design: gpgpu_chiplets
stamp: 20260712-121420Z
closes_review: spec_review_g3_recursive_post_c3c_20260712-113205Z.md
closed_findings: [H-02, M-04, H-03, Y-01, L-01, L-02, L-03, active-stale-drain]
method: "main-agent baseline + adjudication -> single bba-architect (shared cross-cutting registries) -> main-agent independent machine verification + mas.json hash/self-hash refresh"
rtl_modified: false
claude_harness_modified: false
idea_modified: false
residual_ledger_written: false
handoff_touched: false
bb_spec_review_run: false
ready_for_rtl: CLOSED
mas_json_self_hash: "ee6575b43497a97b33c84a725bc36b702b4b4e496afaa4cc563996d4835d7f32"
prior_self_hash: "0e96566790907dad…"
stop_point: G3_user_gate
---

# G3 Directed Fix Round C3D — PA / Clock / Drain / Machine-Contract Closure

> Closes the eight findings of the post-C3C independent recursive review
> (`spec_review_g3_recursive_post_c3c_20260712-113205Z.md`: 2 HIGH, 2 MEDIUM, 3 LOW + the active
> stale-drain values that review surfaced). Spec-only. No RTL / `.claude/**` / `idea/**` modified;
> no synthesis; no `bb-spec-review`; no residual ledger; no handoff. **`ready-for-rtl` stays CLOSED —
> stop at the G3 user gate.** A fresh independent strict re-review + explicit user authorization are
> required before any handoff opens.

## 0. Scope & method

The review returned **CRITICAL 0 / HIGH 2 / MEDIUM 2 / LOW 3** — harness gate PASS, strict zero-HIGH
gate FAIL. C3D closes the two HIGH (H-02 control-plane 64-bit PA propagation; M-04 common-mode
PLL/clk_sys clock-loss observability), the two MEDIUM (H-03 drain implementation margin; Y-01 malformed
machine-readable YAML), the three LOW (L-01 M13 packed-width arithmetic; L-02 stale-artifact note; L-03
PA-width split), **and** the active stale drain values the review flagged as live (`1860`/`7428` in the
CDC crossing matrix; `1032` in the PPA budget).

Method: I established the on-disk baseline and adjudicated each fix, dispatched all spec-content edits
to a single `bba-architect` sub-agent (one agent, not parallel domains — the cross-cutting registries
`clock_reset_crossing_matrix.yaml` / `ppa_budget.yaml` / `control_plane_timeout_constants.md` are shared
across every finding, so disjoint-ownership parallelism would race on them), then **independently
re-verified everything from disk** and solely owned `mas.json` (all values, every output sha256, the Nix
self-hash — the architect never touches it).

## 1. Verdict

- **All 8 findings CLOSED on disk with machine evidence.** Machine layer GREEN.
- **`ready-for-rtl` NOT opened.** Per standing policy this round does not run a re-review or authorize a
  handoff; a fresh independent strict spec-review plus explicit user authorization are the gates.

## 2. HIGH closures

### H-02 + L-01 — genuine 64-bit control PA propagation with M06 as the sole narrowing boundary
**Defect (review):** the C3C `pa[63:32]==0` firewall in M06 referenced upper PA bits that the 32-bit
M11/M13/M16 masters and M13's 73-bit CDC word could not carry — a manifest-says-64 / modules-say-32
contradiction that made the "no silent truncation" closure unrealizable.

**Fix on disk:**
- **M11** `mas/M11_hipi_endpoint/MAS.md:32` (+`datapath.md:51`): ctrl master `m_ctrl_axil_*` now
  **AXI4-Lite 64-bit AWADDR/ARADDR, 32-bit WDATA/RDATA**; explicit note that HIPI transports full 64-bit
  system PA upstream so no address bits are lost at this hop. Prior "32-bit" tombstoned.
- **M13** `mas/M13_hipi_ctrl_cdc_bridge/{MAS,datapath,tasks}.md`: both slave (from M11) and master
  (to M06) sides **64-bit addr**; CDC packed request word **DataWidth = 107**, decomposition
  `AWADDR[63:0] + AWPROT[2:0] + WDATA[31:0] + WR[0] + rsv[6:0]` — **machine sum 64+3+32+1+7 = 107**
  (verified). The withdrawn `73` is tombstoned with the L-01 note (its stated decomposition summed to
  75, not 73 — arithmetic error, and it was sized for a 32-bit addr). Epoch sidecar (16-bit) remains a
  separate compare, not packed (preserves the `cbb_req_ack_sync` signature).
- **`mas/interfaces/axi4_lite_32.yaml`**: already declared 64-bit AWADDR/ARADDR; its
  `per_channel_packed_width` reconciled from the stale **103** (`{AWADDR:64,AWPROT:3,WDATA:32,WSTRB:4}`)
  to **107** with the M13-consistent decomposition (WR flag + rsv, not WSTRB); 103 tombstoned.
- **M16** `mas/M16_jtag_tap_debug_gateway/MAS.md:24,35`: JTAG master is natively 32-bit; address is
  **explicitly zero-extended `{32'h0, addr[31:0]}`** at the M16→M06 ingress boundary. By construction
  JTAG can never set `pa[63:32]≠0`, so it always passes the M06 upper-PA guard (only the aperture check
  can reject it). The M06 ingress port is therefore uniformly 64-bit across both masters.
- **M06** `mas/M06_ctrl_ingress_mux/{MAS,verification}.md`: ingress ports (`hipi_axil_m_*`,
  `jtag_axil_m_*`) **64-bit addr**; egress to M07 **32-bit addr**. M06 is the **sole legal narrowing
  boundary**: it checks `pa[63:32]==0` **and** `pa[31:16]==16'h4000` (aperture); on failure → DECERR
  + first-fault (`pa_hi_violation_o`) and **no transaction reaches M07** (no low-32 leak); only a
  qualified transaction forwards `addr[31:0]`.
- **M07/M05/M08** remain 32-bit with an explicit "below the M06 narrowing boundary — never see
  pa[63:32]" note. The C3C 10-case alias enumeration is **extended** with the `pa[63:32]≠0` cases and
  the zero-extended-JTAG case (AW and AR independently), preserving single-owner / unique-response / no
  silent-truncation.

**Port-width matrix (verified from disk):** M11 ctrl → M13 → M16 → **M06 ingress = 64-bit addr**;
**M06 egress + M07 + M05 + M08 = 32-bit addr**; single narrowing point at M06.

### M-04 — common-mode PLL / clk_sys clock-loss now observable via a ref-domain watchdog
**Defect (review):** M02's single shared `gpgpu_pll_wrapper` (one VCO + 4 dividers) produces all four
roots incl. `clk_sys`; the C3C "closure" placed the C-04 watchdog on `clk_sys` itself, which dies with
the PLL. A common-mode PLL/VCO failure killed `clk_sys` and its watchdog together → silent hang, and the
C3C text overclaimed this as the "SOLE closure for the truly-clock-dead sub-case."

**Fix on disk (`mas/M02_clock_reset_manager/{MAS,FSM,datapath,verification,DFT,tasks}.md`):**
- A watchdog in the **`ref_clk_i` domain** (25 MHz — the only truly-always-on net, upstream of the PLL).
  `clk_sys` emits a low-speed heartbeat toggle (`HEARTBEAT_DIV=64`), synchronized into the ref domain
  via 2FF. FSM: `WD_DISARMED → WD_ARMED` only after `locked` is observed **and** a first heartbeat
  toggle is seen (no false-fire during boot); once armed, **16 consecutive ref cycles with no toggle OR
  a `locked` drop → `WD_FATAL`**, latching the new sticky port **`common_clock_loss_fatal_ref_o`**
  (cold-POR-clear only). The watchdog is clocked by `ref_clk_i` only — it reaches and holds `WD_FATAL`
  with `clk_sys`/PLL fully dead.
  *(Latent-bug correction by the architect: `hb_watchdog_count_q` widened `[3:0]→[4:0]` so it can hold
  the reload value 16 — a 4-bit field cannot. Kept self-consistent with the "reset to 16" wording.)*
- **Clockless observability** (`mas/M01_gpgpu_chiplet_top/{MAS,datapath,FSM,verification}.md` +
  `arch_spec/SYS/top_level_interface_inventory.yaml`): `irq = irq_masked_clk_sys |
  common_clock_loss_fatal_ref` where the second term is a **purely combinational OR at the M01 pad
  boundary** (no clk_sys flop in its path), **bypassing IRQ_MASK**. Total clk_sys loss is therefore
  still externally observable on the existing `irq` pad. **No new pad** — `aggregate_top_level_pin_count`
  stays **2645** (verified). On recovery the sticky bit is also synced back to clk_sys for M05
  first-fault/status; the pad assertion does not depend on that sync.
- **Overclaim narrowed** (`mas/M03_local_system_controller/FSM.md §4.1`, verified line 85): the C-04
  clk_sys watchdog is explicitly scoped to **per-domain** clock loss only (a per-domain root dies while
  clk_sys survives); the "SOLE closure for the truly-clock-dead sub-case" claim is superseded, with the
  shared-PLL/clk_sys common-mode case assigned to the new M02 ref-domain watchdog.
- Contracts updated: `clock_generation_and_test_clock_contract.md` (new §2a.3a), `ras_fault_containment.md`
  (new clock-loss RAS category), `clock_reset_crossing_matrix.yaml` (CDC-12: heartbeat clk_sys→ref,
  locked→ref, sticky-fatal ref→clk_sys), `control_plane_timeout_constants.md` (ref-domain watchdog row).

## 3. MEDIUM closures

### H-03 — M09/M12 drain bound gains a real implementation margin, semantics pinned
**Defect (review):** the C3C `1056` rested on a 1-cycle round-up; a plausible extra drain-empty
observation register stage or `counter-start=1` would spuriously EPOCH_FATAL a legitimate max-load drain.

**Fix on disk (`mas/M09.../{FSM,MAS,datapath,verification,DFT,tasks}.md` + M12 mirror):**
`DrainTimeoutCycles = 1088` (both sides identical) = **1055 modeled worst case (1024+23+4+4) + 33
implementation margin**. **Pinned semantics:** counter enters DRAIN at **0**; each cycle evaluates
`drain_empty` **first** (all 5 FIFOs empty AND no outstanding B/R → EPOCH_OK); EPOCH_FATAL only on
`!drain_empty && epoch_drain_count_q >= 1088`; compare is `>=`. Assertions renamed `_1056→_1088`
(chain `_1860`/`_7428`→`_1032`→`_1056`→`_1088` retained in tombstone).

**Independent model (main agent):** off-by-one probes over counter-start {0,1} × observe-register stages
{0,1,2} → worst counter 1058 < 1088 (all safe; 33-cycle margin absorbs every case).

### Active stale drain values purged (review §3 corroboration)
- `arch_spec/SYS/clock_reset_crossing_matrix.yaml`: the **active** `1860` (M09) / `7428` (M12)
  `FIFO_DEPTH × M10_SERVICE_WINDOW` formulas replaced with `1088` + full derivation; `1860`/`7428`/
  `1032`/`1056` now appear only in `[WITHDRAWN]`/provenance clauses.
- `arch_spec/SYS/ppa_budget.yaml`: active `1032` → `1088`; old values tombstoned.
- `arch_spec/SYS/control_plane_timeout_constants.md`: M09/M12 entry → `1088`.

### Y-01 — malformed machine-readable YAML fixed; full sweep clean
- `arch_spec/SYS/hipi_standard_profile_matrix.yaml:103`: the `scheduler_priority` scalar containing
  `2026-07-12:` (colon-space → YAML read a nested mapping) is **fully double-quoted**. Other
  `scheduler_priority` lines checked — no remaining colon hazard.
- `mas/interfaces/hipi_external_paif_flit.yaml`: `ack_lag_guard_decomposition_rc01_2026_07_12`
  restructured into a **mapping** with a `components:` sub-key holding the sequence, and
  `total_ack_lag_guard` / `depth_decision_rc01` as sibling keys — resolving the sequence-vs-mapping
  sibling collision. All values preserved.
- **Independent sweep:** `yaml.safe_load` over all 37 `arch_spec/**` + `mas/interfaces/**` + `mas/**`
  YAML → **0 parse failures** (was 2). The freshness gate remains hash-only; the parse guarantee is now
  restored for the files themselves.

## 4. LOW closures

- **L-01** — closed with H-02 (M13 DataWidth 73/75→107; see §2).
- **L-02** — the historical `spec_fix_g3_round_c3b_*.md` is **immutable** and was not edited; its old CRC
  golden set is correctly frozen provenance. Supersession is noted here in the artifact only. *(Related:
  the CRC vectors in `mas.json`'s `closure_metadata_round_c2/c3b` blocks are likewise frozen historical
  records of those rounds — the live CRC authority is the arch_spec generator doc + C3C metadata, which
  carry the current V1=0x000/V2=0x18C/V3=0x1B1/V4=0x00D/V5=0x07F. Editing historical closure_metadata
  would itself be a provenance violation, so they are left intact.)*
- **L-03** — `arch_spec/ID/address_map.yaml` `system_physical_address_width_bits:64` vs
  `gpgpu_device_physical_address_width_bits:32` retained as an intentional split, now consistent with the
  genuinely-64-bit control ingress that terminates (narrows) at M06.

## 5. mas.json refresh (main-agent owned)

- Live value edits: M13 `DataWidth 73→107` (1 site); M09+M12 `DrainTimeoutCycles 1056→1088` (2 sites),
  each with C3D derivation + pinned counter/compare semantics; C3C drain sub-blocks converted to
  `_withdrawn_DrainTimeoutCycles_c3c` tombstones.
- New `closure_metadata_round_c3d_2026_07_12` block (scope, closed-list, main-agent evidence).
- **All 39 drifted output sha256 refreshed**; **Nix blank-field self-hash recomputed**
  `0e96566790907dad… → ee6575b43497a97b33c84a725bc36b702b4b4e496afaa4cc563996d4835d7f32`.
- Serialization stable (on-disk == canonical `json.dumps(indent=2, ensure_ascii=True)+"\n"`); self-hash
  reproduces under the documented convention (verified).

## 6. Machine verification (all re-run by main agent from disk)

| Check | Method | Result |
|---|---|---|
| YAML parse sweep | `yaml.safe_load` × 37 (arch_spec+interfaces+mas) | **0 failures** (Y-01 closed) |
| M13 packed width | field machine-sum | **64+3+32+1+7 = 107** (73/75/103 tombstoned) |
| Drain 1088 model | fresh off-by-one probe, no C3C-script reuse | worst counter **1058 < 1088**, all safe |
| Active-vs-tombstone | grep active drain tokens | **no active 1860/7428/1032/1056**; sole active = 1088 |
| Port-width matrix | grep M11/M13/M16/M06/M07 addr widths | 64-bit → M06 → 32-bit; single narrowing boundary |
| Clock-loss observability | M02 ref-domain WD + M01 clockless irq OR | independent of shared PLL; pin count **2645** unchanged |
| RDL regression | `systemrdl-compiler 1.32.2` elaborate | **zero-error; 14/14 we-fields** connectable (M-01 stays closed) |
| mas.json | JSON load + freshness | valid; `verify_mas_outputs` **ok=True checked=126 drift=0 missing=0** |
| Self-hash | Nix blank-field recompute | **reproduces** `ee6575b43497a97b…` |
| Frozen RTL | `git status --porcelain rtl/gpgpu rtl/dram` | **zero diff** |

## 7. Constraints honored

Spec-only. No RTL (`rtl/gpgpu/**` + `rtl/dram/**` verified zero git diff) · no `.claude/**` · no
`idea/**` · no synthesis · no `bb-spec-review` · no residual ledger · no handoff opened/closed ·
**`ready-for-rtl` NOT opened**. Python via `BB_CAD_PYTHON`. mas.json Nix self-hash convention followed;
architect never touched mas.json. Withdrawn values isolated in `>`-quoted/`_withdrawn_*` tombstones,
never silently deleted. Edits confined to `mas/M*/`, `mas/interfaces/*.yaml`, `arch_spec/**`.

## 8. Stop point

**G3 user gate.** All eight post-C3C review findings are closed with machine evidence; machine layer
GREEN; `ready-for-rtl` remains CLOSED. Per the spec-review iteration policy I am **not** auto-starting a
re-review. The natural next step is a **fresh independent recursive strict spec-review** (separate round,
requires your explicit authorization). Only after that passes strict (CRITICAL==0 && HIGH==0) and you
separately authorize the handoff should `ready-for-rtl` open. Awaiting your decision.
