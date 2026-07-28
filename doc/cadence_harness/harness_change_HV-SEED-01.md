# Harness change HV-SEED-01 — verification plan-seed producer + compile-plan adaptation + arch successor

- **Change ID**: HV-SEED-01
- **Date**: 2026-07-22
- **Type**: arch/MAS verification-contract successor round + compile-plan harness adaptation (`.claude/**` + designs/gpgpu_chiplets MAS/arch generated artifacts)
- **Authorized by**: user (narrowly-scoped arch/MAS verification-contract successor round)
- **Predecessor gap**: after HV-EMIT-01, the verification round advanced to the CONTRACT stage and hit `BLOCKED_INPUT` — `compile_plan.py` required a machine-readable `verification_plan_seed.json` (MAS emitted only `verif_plan_seed.md`) AND its `_compile_requirements` looked for `requirements[].{req_id,evidence_owner}` while canonical traceability is `items[].{requirement_id,verification_method}` → silent 81→0 collapse.

## What was built

### Verification side
- `.claude/schemas/verification_plan_seed.schema.json` (v1.0.0) — released seed schema; content_hash fixed-point; exactly 81 requirements; 6 WPs; 14-producer/7-leg/168-bit first-fault; honest_boundary; coverage + formal policy.
- `.claude/scripts/verification/generate_verification_plan_seed.py` — deterministic producer. Projects requirement VALUES from `requirement_traceability_mas.json` (merges multi-authority duplicate rows; OI-MEM-* excluded from the 81), verification-planning CLASSIFICATION from a NEW `mas/verification_plan_assignment_table.json`, and the first-fault matrix verbatim from `mas/interfaces/first_fault_event.yaml`. Byte-idempotent, atomic, fail-closed (count!=81 / dup / missing owner-method-WP-gate / unknown WP / producers!=14 / method-conflict / hash-mismatch). Emits JSON + a generated `verif_plan_seed.md` VIEW.
- `.claude/scripts/verification/compile_plan.py` — repaired: schema-aware `_select_requirements_schema` (released-seed-first; REQ_SCHEMA_UNKNOWN / REQ_SCHEMA_NEEDS_SEED instead of a silent 0-req plan); `_verify_seed_binding` (SEED_AUTHORITY_STALE / SEED_CONTENT_HASH_MISMATCH — a run-local seed not byte-bound to the released authorities is rejected); machine-readable diagnostics (input/output/dropped/duplicate/missing_fields/unknown_ids/source_hashes/selected_schema_version); enforces input==output==81, dropped==0; `write_scope_template` expansion so the seed stays run-tag-agnostic.

### Architecture-release side (spine additions to land the successor)
- `.claude/schemas/architecture_release_report.schema.json` — added `verification_seed_successor` to the `release_kind` enum + a `verification_seed_binding` property.
- `.claude/scripts/assemble_architecture_release.py` — `aggregate_verification_seed_variant()` + `_verification_seed_fanin()`: binds seed + md view + assignment table + proof into a `composite_release_envelope.json`, seed-scoped fan-in (schema-valid + content_hash fixed-point + counts 81/14 + proof PASS), `promotes_mas_bytes=false`. CLI: `--release-kind verification_seed_successor --release-id --candidate-id --predecessor-id`.
- `.claude/scripts/architecture_candidate.py` — `seal(--candidate-id ...)` explicit-id override (fail-closed: ARCH-C-<4d>, no dir collision, strictly monotonic) to resolve the directory-counter-vs-logical-id offset (ARCH-C-0005 was logically occupied without a sealed dir).

### Released design artifacts (designs/gpgpu_chiplets)
- `mas/verification_plan_seed.json` (content_hash `20b50c08…`, sha256 `d9c564b7…`, 81 SYS / 14 producers / 6 WPs, bound ARCH-R-0004/ARCH-C-0006).
- `mas/verif_plan_seed.md` (regenerated VIEW; was hand-authored, now generated).
- `mas/verification_plan_assignment_table.json` (NEW verification-planning classification authority; 81 SYS → WP/owner/disposition/e2e).
- `architecture/contracts/coverage/proof_of_no_rtl_semantic_impact.json` (v3.0-successor-HV-SEED-01, PASS, re-anchored to RTL-C-0024; prior v2.0 retained in git + ARCH-R-0003 report intact).

## Successor release
- **ARCH-R-0004** / candidate **ARCH-C-0006** (predecessor ARCH-R-0003), `verification_seed_successor`, iteration-free (design_iteration_count stays 3/3).
- Journal seq 75 `RELEASE_PROMOTED ARCH-C-0006 → ARCH-R-0004` chained onto seq 74; `verify --rebuild` no tamper.
- flow-state accepted_release_id=ARCH-R-0004, accepted_architecture_candidate_id=ARCH-C-0006.
- **proof_of_no_rtl_semantic_impact=PASS** — 5/5 anchors byte-identical (RTL-C-0024 rtl_artifact `6a5cd3a1`, manifest `6d890bc0`, PRD `4739ad76`, mas `fa77ab3a`, coverage policy `6bd9ee61`).
- ARCH-R-0003 preserved as predecessor; ARCH-R-0001/0002/0003 untouched.

## Tests + independent review
- `.claude/tests/test_verif_plan_seed.py` — **33/33** (6 positive incl determinism/idempotence/JSON↔MD identity + full compile_plan chain + HV-EMIT-01 pipeline still passing; N1–N12 negatives; N5/N8/N9/N12 non-vacuity pairs).
- Independent non-vacuity review (main agent): 4 orthogonal mutations each break exactly the guarding checks (disabled count-check→N5/N6a; disabled seed-binding→N3a/N3b/N11; disabled first-fault-check→N9).
- Independent authority-duplication review: 0 requirement-value drift (seed method+gate == traceability for all 81 SYS); seed SYS set == traceability SYS set (81==81). The seed projects, never redefines.
- Regression: arch H6 release suite 42/42, HV-EMIT-01 suite 42/42 — no regression from the spine additions.

## Lint / typing
- `ruff --select F,E9` clean on all changed scripts + both test files; `pyright` 0/0/0 on the arch spine files; all 3 schemas valid draft-07.

## Constraints honored
- No product RTL, no PRD requirement semantics, no MAS interface/FSM/CDC/counter semantics, no coverage target/eligibility changed. No ready-for-synth, no synthesis. Blocked run-1784719085 immutable (still BLOCKED_INPUT, not retroactively completed). `.claude/**` freeze restored after this round.
