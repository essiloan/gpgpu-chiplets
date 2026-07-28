# Harness change HV-EMIT-01 — verification stage-report emitter

- **Change ID**: HV-EMIT-01
- **Date**: 2026-07-22
- **Type**: cadence-harness verification-spine repair (`.claude/**` only)
- **Authorized by**: user (dedicated harness-repair round)
- **Root cause fixed**: the verification spine had per-stage schemas
  (`verif_<stage>_report.schema.json`) and consumers (`build_release_flow_join`,
  `validate_stage`, `fanin`, `assemble_release`) but **no producer** that WRITES the
  stage envelope. This made env seal → fan-in → release structurally unreachable and
  produced the RTL-C-0024 verification round's `BLOCKED_TOOL` verdict. Matches the
  "Verif Stage 1–4 need live EDA / emitter" backlog note.

## Exact file delta

| Change | File | Digest (sha256[:16]) | Lines |
|--------|------|----------------------|-------|
| NEW | `.claude/scripts/verification/assemble_verification_stage_report.py` | `6ea5596b040efc0a` | 417 |
| NEW | `.claude/tests/test_verif_stage_emitter.py` | `da04c146849038e6` | 624 |
| MOD | `.claude/scripts/verification/build_release_flow_join.py` | `c41e1b87de9981ab` | — |
| MOD | `doc/cadence_harness/cadence-harness-guide.md` (§6.V + §6.V.1) | — | — |

No product RTL, ARCH, PRD, MAS, coverage policy, or any file outside `.claude/**`
(plus this doc) was modified.

## What the emitter does

`assemble_verification_stage_report.py` — deterministic, schema-driven per-stage envelope
producer for the 6 non-terminal stages (contract/env/test_package/dynamic/formal/coverage);
`release` remains the OUTPUT of `assemble_release.py`.

Binding properties (all test-pinned):
- **verdict computed from binding checks, not caller-asserted** — a caller `claimed_status`
  more favorable than computed → `CALLER_ASSERTED_VERDICT`.
- **freshness** — evidence candidate id/digest must match the sealed manifest
  (`CANDIDATE_MISMATCH`).
- **evidence integrity** — every declared input/output re-hashes exactly inside
  run-root/candidate-root (`EVIDENCE_HASH_MISMATCH`/`EVIDENCE_MISSING`); path escape /
  worktree fallback → `PATH_ESCAPE`.
- **fail-closed states** — OPEN/UNDETERMINED/NOT_RUN/timeout/below-threshold never become
  `passed`/`proven`.
- **canonical + atomic + idempotent** — sorted-key JSON, atomic replace, identical inputs
  reproduce an identical output sha256 (no wall-clock).
- **input interface** — `--evidence <json>` or `--evidence-list <listfile>` (exactly 1 line);
  NO shell `$ARGS` word-splitting (avoids the RTL-C-0023-class token-loss defect).

`build_release_flow_join.py` was de-hardcoded (was a Stage-0 fixture stub pinned to
`RTL-C-0008`/`run-1784175968`): identity/profile/plan/coverage/requirement verdicts now
derive from the actual emitted stage reports; mandatory stage reports use `load_required`
(absence = hard failure); the premature `release` stage entry was removed (fan-in runs before
release assembly).

## Tests + independent non-vacuity review

`test_verif_stage_emitter.py`: **42/42 checks pass** — 6-stage positive path, idempotence,
full pipeline (emit → join → fanin valid → assemble_release accepted), N1–N19 negative
(fail-closed) cases, and N1/N7/N10/N12/N17 mutation pairs (`*_mutant_rejected` +
`*_control_passes`) proving discrimination.

Independent reviewer (main agent) ran three orthogonal emitter mutations to prove the suite
is NON-VACUOUS:
- fake-green `compute_verdict` → 8 verdict checks flip to FAIL (N1/N2/N7/N8/N9/N10/N11/N12).
- disabled hash verification → 2 checks FAIL (N5/N6).
- disabled path-escape check → 1 check FAIL (N13).
Emitter restored to `6ea5596b040efc0a`; 42/42 green.

## Lint / typing

- `ruff --select F,E9` clean on all of `.claude/scripts/verification/*.py` (20 scripts) and
  the new test. (The whole-harness 593-error baseline debt lives in `.claude/tests/deleted/`
  and skill assets — pre-existing, out of scope; the arch-gate principle is to lint only the
  stage's own files.)
- `pyright` 0/0/0 on the 3 changed/new files.
- `shellcheck` clean.

## Acceptance

Accepted only after emitter + schema + fan-in + assembler + mutations all pass — confirmed
above. Related: `designs/gpgpu_chiplets/.handoff/harness-backlog-rtl-seal-source-closure.md`
(seal source-closure backlog, separate change). After this round the `.claude/**` freeze is
restored; product verification restarts via `/bba-guru-verification gpgpu_chiplets --engine
verilator` on RTL-C-0024 (new run id, Phase 0 restart, prior smoke evidence diagnostic-only).
