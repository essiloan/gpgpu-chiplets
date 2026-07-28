# Harness change HV-MIRROR-01 — RTL flow-state mirror atomicity + typed tool-result semantics

Date: 2026-07-23. Scope: `.claude/**` + harness tests only. Separately authorized harness-only
repair round. Closes RTLDEF-VER-010 (stale flow-state mirror) and RTLDEF-VER-009 (runner-success
conflated with tool-pass / stage-pass) from the RTL-C-0027 closure register.

## Problem

1. **Stale mirror (VER-010).** `rtl_state.record_release()` set `active_rtl_candidate_id` only
   when it was `None`. A stale `RTL-C-0013-pending` left from a prior round survived promotion, and
   no verb re-pointed the per-stage `rtl_candidate_id` mirrors. Live gpgpu_chiplets snapshot showed
   `accepted=RTL-C-0027` but `active=RTL-C-0013-pending`, stages bound to C26/C12. The durable
   journal (events.jsonl seq 186–188) was correct; only the mutable mirror had desynced.

2. **Typed tool-result conflation (VER-009).** The job runner correctly records `runner_status`,
   `rc`, `expect_rc`, `declared_typed_status` as distinct fields, but nothing downstream computed a
   tool-exit verdict. `RTL-C-0027-LINT-304.result.json` = `{runner_status:pass, rc:5, expect_rc:0,
   declared_typed_status:unknown}` and `rtl_static_report.tool_evidence[0]` = `{exit_code:5,
   errors:20, waived:20, status:"pass"}` — a tool that exited 5 was hand-classified pass with a
   prose "waived" count and no typed waiver record. `lint_clean` and the gate accepted it.

## Fix (5 sites, all `.claude/**`)

1. `rtl_state.py::record_release` — atomically pins accepted **and** active **and** the release
   stage's candidate mirror to the promoted id (unconditional overwrite of a stale active).
2. `rtl_state.py::resync_from_journal` + `resync-from-journal` CLI verb — RTL twin of
   `architecture_state`'s. Overlays journal-authoritative status/active/accepted + per-stage
   candidate mirrors; **preserves** coordinator-owned `design_iteration_count` unless the journal
   carries an authoritative `DESIGN_ITERATION_BUMPED` signal (RTL emits none today, so the
   FINDING_ROUTED proxy of 18 must NOT clobber the manifest truth of 7). Appends no events;
   fail-closed on a broken/tampered chain (never overwrites from a bad journal).
3. `rtl_event_journal.py::rebuild_state_snapshot` — advances active to the promoted id on
   CANDIDATE_PROMOTED, stamps per-stage `rtl_candidate_id`, computes `design_iteration_count` +
   an `iteration_count_authoritative` flag (mirrors architecture_event_journal preference order).
4. `assemble_rtl_report.py::tool_verdict_ok` — new typed predicate: any gating `tool_evidence`
   entry with `exit_code != expect_rc` (default 0) or a non-pass `status`/`declared_typed_status`,
   with no externally-authorized waiver, forces `lint_clean=false`. Stamped onto
   `rtl_artifact.static_status.tool_verdict_ok`. External waiver = ledger-backed shape
   (`waiver_id`+`approver`+`expires_at`+`scope`); a bare `{authorized:true}` or prose `waived`
   count does not discharge.
5. `_gate_common/gate_runner.py` — new rtl-gate check `tool_verdict_ok` re-asserts the field
   (strict when present, default-pass when absent for legacy byte-compat). A producer cannot
   self-grant a pass.

Schemas (additive, legacy-safe): `rtl_artifact.static_status.tool_verdict_ok`,
`rtl_static_report.tool_evidence.items.{expect_rc,waiver}`.

## Tests

`test_rtl_mirror_typed_semantics.py` — 18 guards (M1–M9 mirror, T1–T7 typed semantics), covering
stale-mirror overwrite, resync repair + idempotence, tampered/duplicate journal fail-closed,
missing candidate id (recover-or-none, no fabrication), per-stage mirror + iteration count,
promotion advancing active over a stale id, coordinator iteration-count preservation, rc-match vs
rc-mismatch, declared-unknown, bare-vs-external waiver, gate false-PASS rejection, legacy default.
Independently mutation-verified: reverting each of the 5 fix sites fails exactly the intended
guard(s) and no others. `test_rtl_release_recovery.py` (5/5) unaffected.

## Live repair applied

`resync-from-journal` on gpgpu_chiplets repaired the live snapshot (via the verb, never hand-edit):
`active` C-0013-pending→C-0027, stage mirrors C26/C12→C-0027, status RELEASED→HANDED_OFF,
`design_iteration_count` preserved at 7. Idempotent (2nd/3rd runs `changed={}`). Schema-valid.
Journal unchanged at 188 events. Sealed RTL-C-0027 candidate byte-intact.

## Not in scope / pre-existing

`test_arch_h0_contracts.py` fails because `audit_harness_layout.py --check-surface-integrity`
crashes (traceback → empty stdout → JSONDecodeError) on this tree — the known untracked-worktrees
audit-crash backlog item. References none of the files changed here; pre-existing and independent.
