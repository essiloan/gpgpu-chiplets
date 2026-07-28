# JasperGold CDC Pitfalls (cadence_harness)

Known failure modes of `bb-check-cdc` and their fixes.

## 1. `Checking out license` then abort

**Cause:** JasperGold is a separately-licensed formal tool; CDC consumes a
JasperGold-CDC feature, more constrained than the base Genus/Xcelium license.
**Fix:** unlike lint (which falls back to xrun), formal CDC has NO open-source
equivalent. License failure → `error=CDC_LICENSE_FAILED` → escalate-user. The
parser never fakes a pass.

## 2. `elaborate` fails before CDC runs

**Cause:** RTL has syntax errors or a missing submodule, so JasperGold cannot
build the hierarchy.
**Fix:** run `bb-check-lint` first (zero syntax error is a prerequisite). The
runner classifies this as `CDC_ELABORATE_FAIL` and the guru loops back through
lint.

## 3. CDC needs clock-domain declaration to be meaningful

**Cause:** without `clock <clk> -domain <d>` and `set_clock_groups -asynchronous`,
JasperGold treats every crossing as synchronous and reports zero violations
(false clean).
**Fix:** `render_cdc_tcl.py` always emits a `clock ... -domain ...` line for
every clock in `MAS.clock_domains`, plus a conservative `set_clock_groups
-asynchronous` default (each domain its own group). If MAS lacks
`clock_domains`, the renderer warns and check_cdc runs domain-unaware — that
result is informational only.

## 4. Over-waiving hides real bugs

**Cause:** a broad waiver regex (e.g. `.*data.*`) waives real unsynchronized
buses.
**Fix:** the bundled `cdc_waiver.tcl` is anchored on the 2ff-sync CBB signature
and specific signal mnemonics (`req|ack|valid|ready`, `rd_ptr|wr_ptr`, etc).
Never add a `.*` blanket waiver. Review every `waived=true` finding.

## 5. Multi-bit bus crossing flagged per-bit

**Cause:** a 32-bit data bus through a 2ff-sync is structurally wrong (2ff is
single-bit), but JasperGold may report all 32 bits or just the first.
**Fix:** the waiver only matches single-bit synchronizer instances; multi-bit
buses are NEVER waived and must use FIFO/handshake (see
`Gotcha/cdc_false_positives.md`). Do not hand-wave these.

## 6. Quasi-synchronous domains falsely flagged async

**Cause:** clocks derived from the same PLL (e.g. 500 MHz and 250 MHz via
divide-by-2) have a deterministic phase relationship — not a true async
crossing. JasperGold may still flag them.
**Fix:** mark the pair as `quasi_sync` in MAS; `render_cdc_tcl.py` substitutes a
`quasi_sync_<...>` marker that the waiver matches. Do NOT add a blanket waiver.

## 7. RDC (reset domain crossing) noise

**Cause:** `check_rdc` flags reset-domain crossings that look like CDC. Many
are real (async reset deassertion), some are benign (POR).
**Fix:** the parser lumps RDC findings into the same `violations[]` list. Treat
real RDC bugs the same as CDC — they cause metastability. POR-only resets are
waived via `reset_sync` signature in the waiver deck.

## 8. CDC report file empty but exit 0

**Cause:** JasperGold ran but the design had no clock declarations (see #3) —
`report_cdc` wrote an empty report.
**Fix:** the parser fail-closes: empty report + no CDC evidence in log →
`valid=false`. Re-render the TCL with explicit clock domains from MAS.
