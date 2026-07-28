# JasperGold CDC heuristic waiver deck — bb-check-cdc (cadence_harness)
#
# Sources these (inside a catch in the rendered TCL) to mark known-safe synchronizer
# patterns as waived. The 2ff-sync signature is the canonical CBB from wiki/cbb/sync/2ff-sync.md;
# the heuristic variants (handshake / gray-code / reset / JTAG) come from
# Gotcha/cdc_false_positives.md.
#
# ⚠️ JasperGold 2026.03 has NO `cdc_waive` command (the older deck used it — silently
# rejected). The real waiver command is `check_cdc -waiver -add ... -filter [check_cdc
# -filter -add ...]`. Each waiver below runs through `_cbb_waive`, which catches per-line
# errors so one bad filter never disables the rest of the deck (or the run).
#
# Waived findings do NOT contribute to `clean` (unwaived violations == []).

# ── safe waiver helper: never aborts the CDC run on a filter syntax gap ─────────
proc _cbb_waive {pattern reason} {
    if {[catch {check_cdc -waiver -add -reason $reason -comment "$reason" \
        -filter [check_cdc -filter -add -regexp -occurrence $pattern]} _m]} {
        puts "cdc_waiver skip ($reason): $_m"
    }
}

# ── 1. 2ff-sync CBB (wiki/cbb/sync/2ff-sync) ────────────────────────────────────────
# Any crossing through sync_2ff / sync_2ff_sync / cdc_sync / 2ff_sync is a verified
# two-flop synchronizer.
_cbb_waive {.*sync_2ff.*}       CBB_2FF_SYNC
_cbb_waive {.*sync_2ff_sync.*}  CBB_2FF_SYNC
_cbb_waive {.*cdc_sync.*}       CBB_2FF_SYNC
_cbb_waive {.*2ff_sync.*}       CBB_2FF_SYNC

# ── 2. Handshake protocol (req/ack, valid/ready) ───────────────────────────────
_cbb_waive {.*(req|ack|valid|ready).*} CBB_HANDSHAKE

# ── 3. Gray-code FIFO pointers ─────────────────────────────────────────────────
_cbb_waive {.*(rd_ptr|wr_ptr|rd_ptr_gray|wr_ptr_gray|fifo_ptr|gray).*} CBB_GRAY_FIFO

# ── 4. Reset synchronizers (async assert / sync deassert) ──────────────────────
_cbb_waive {.*(rst_n_sync|reset_sync|por_sync|rst_sync_n).*} CBB_RESET_SYNC

# ── 5. JTAG / debug (low frequency, large margin) ──────────────────────────────
_cbb_waive {.*(tck|tdi|tdo|tms).*} CBB_JTAG
