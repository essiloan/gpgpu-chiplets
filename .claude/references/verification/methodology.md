# Verification Methodology — cadence_harness `bba-guru-verification` refactor

Status: reference (proposed target architecture)
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §8

> This note fixes the stable verification methodology for the refactored
> `bba-guru-verification` stage. It is the "how we prove `ready-for-synth`" contract.
> It does not assert that `.claude` runtime already implements this topology; it
> defines the target the runtime and workers must converge on.

## 1. Core principle

> The LLM understands, plans, authors and makes constrained engineering judgements.
> The deterministic runtime executes, counts, validates, tracks and promotes. Any
> `ready-for-synth` verdict must be a machine-rebuildable evidence conclusion, not an
> agent's summary of a log.

Subagents are a means of isolating context and permission. They are **not** a source of
trust. The deterministic evidence spine (candidate identity + typed job results + exact
fan-in + fail-closed release) must exist before any multi-agent fan-out, or fan-out only
multiplies false-green artifacts.

## 2. Three control planes

The harness maintains three independent planes, not one blended "verification status":

| Plane | Content | Rule |
|-------|---------|------|
| **Control plane** | state machine, append-only event journal, spawn/fan-in, retry budget, resource/license locks | drives orchestration only |
| **Evidence plane** | source manifest, commands, exit codes, logs, coverage/proof databases, parsed typed reports, digests | the only input to technical promotion |
| **Knowledge plane** | failure patterns, gotchas, decisions, lesson candidates, reviewed wiki entries | may receive provenance-validated findings; **must never write back a technical verdict** |

Technical promotion reads only control + evidence planes. Knowledge capture and technical
promotion are decoupled: `technical_promotion=accepted` can coexist with
`knowledge_capture=pending_review`, and `technical_promotion=blocked` with
`knowledge_capture=captured`. Neither changes the other.

## 3. Candidate identity

Two immutable digests bind every claim to exactly one set of inputs:

```text
rtl_candidate_id = digest(
  normalized RTL source manifest, include dirs, defines,
  parameters, generated-source manifests, architecture freeze/ADR ids)

verif_candidate_id = digest(
  rtl_candidate_id, verification_profile, compiled plan,
  TB/formal source manifests, tool capability manifest,
  exclusion/waiver ledger snapshot)
```

Any change to source, define, parameter, property, checker, coverage model, profile or an
approved waiver produces a **new** `verif_candidate_id`. Re-running a tool with unchanged
inputs uses a new `run_tag`; it must not overwrite a prior run in place. Stable paths hold
only accepted/generated views — all mutable work lives under
`run_artifacts/verification/<design>/<candidate_id>/runs/<run_tag>/`.

## 4. The 9-state flow

```text
NEW
  -> PREFLIGHTED        deterministic preflight passed
  -> CONTRACT_COMPILED  bba-verif-contract: plan/requirement map/work packages frozen
  -> ENV_QUALIFIED      bba-verif-env: server tools smoke-qualified for the profile
  -> AUTHORING_READY    contract + env both accepted; test authors may write
  -> DYNAMIC_COMPLETE   bba-verif-regression: exact dynamic fan-in terminal
  -> FORMAL_COMPLETE    bba-verif-formal: must-prove property set terminal
  -> COVERAGE_REVIEWED  bba-verif-coverage: metric ledger + holes + closure audited
  -> RELEASE_AUDITED    bba-verif-release: fail-closed promotion recheck done
  -> ACCEPTED           canonical release report emitted; ready-for-synth
```

Every stage may also enter a failure/hold state:

```text
BLOCKED_INPUT | BLOCKED_TOOL | FAILED_TECHNICAL |
FAILED_INFRA | PARTIAL | CANCELLED | SUPERSEDED
```

Hard rule: no transition from `PARTIAL / UNKNOWN / NOT_RUN / TOOL_ERROR` directly to
`ACCEPTED`. Retries create new events and attempts; they never rewrite historical events.

## 5. Topology (1 coordinator + 7 workers)

The user entry `/bba-guru-verification` and the agent name are retained; the agent becomes
a coordinator that owns state/lease/finding-routing/stop-conditions and never directly
writes TB/formal/report. Seven workers each hold one closed responsibility:

`bba-verif-contract` · `bba-verif-env` · `bba-verif-test-author` (re-instanced per
disjoint work package) · `bba-verif-regression` · `bba-verif-formal` ·
`bba-verif-coverage` · `bba-verif-release`.

Nested depth is capped at 2 — workers do not spawn children. Seeds, single tests, single
EDA commands, parsers and merges are **jobs/scripts, never agents**.

## 6. What stays deterministic (never LLM judgement)

Path resolution + digest, JSON-Schema validation, job-matrix expansion + seed generation,
command rendering + shell quoting + return-code capture, license/resource semaphores,
coverage database merge + backend-compatibility checks, parser verdicts +
numerator/denominator, waiver ledger expiry/scope/approver checks, requirement closure
state transitions, final report assembly + candidate promotion, event journal +
compare-and-swap state + retry budget.

## 7. Evidence boundary reminders

- Binary/version existing ≠ app/option/license/headless/report-parser available.
- Process rc=0 is necessary, not sufficient — completion and semantic evidence are also required.
- No error-regex match ≠ test passed.
- High code coverage ≠ functional correctness or requirement closure.
- Formal `proven` supports a claim only with complete clock/reset/assumption/property set and no vacuity/unknown.
- Xcelium and Verilator language semantics, instrumentation and coverage denominators are not interchangeable.
- Frozen GPGPU core internal coverage is not verified by this project's wrapper tests.
