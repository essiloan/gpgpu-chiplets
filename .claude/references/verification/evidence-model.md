# Evidence Model — envelope, grade, provenance, verdict contract

Status: reference (proposed target architecture)
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §11.3, §12

> Every technical promotion reads only machine-checkable evidence. This note fixes the
> envelope every worker emits, how evidence is graded, the source/provenance manifest, the
> three-fold completion requirement and the structured test-verdict contract.

## 1. Stage envelope

All workers emit a uniform envelope; business payload references a stage-specific schema:

```json
{
  "schema_version": "1.0.0",
  "stage": "dynamic",
  "status": "pass",
  "candidate_id": "sha256:...",
  "run_tag": "20260712T090000Z-dynamic-001",
  "attempt": 1,
  "producer": {"kind": "deterministic-runner", "name": "xcelium-job-runner", "version": "..."},
  "inputs":  [{"path": "...", "digest": "sha256:...", "role": "job-manifest"}],
  "outputs": [{"path": "...", "digest": "sha256:...", "role": "dynamic-fanin"}],
  "started_at": "...", "ended_at": "...",
  "diagnostics": [],
  "payload_path": "..."
}
```

Envelope rules:
- `status` enum = `pass|fail|tool_error|not_run|partial|unknown|blocked|cancelled`.
- `pass` is **derived by a validator**, never freely assigned by a worker.
- Every path resolves inside the allowed Babel-root / run-root scope.
- Every consumed artifact carries a digest.
- `unknown` and missing fields must never become `pass` via a schema default.
- Schemas use `additionalProperties=false`; version bumps go through migration.

## 2. `evidence_grade` — ordered enum, aggregate by MIN

Evidence is graded on a total order; a composite claim's grade is the **minimum** of its
parts, never the average:

```text
prompt-asserted
  < smoke-only
  < tool-executed
  < checker-verified
  < coverage-closed
  < formal-proven
  < signoff-qualified
```

Rationale: one `prompt-asserted` input drags the whole claim down to `prompt-asserted`.
Averaging would let strong evidence mask a weak, unproven link. A `ready-for-synth`
release must reach the grade the profile demands on every required claim.

## 3. Source / provenance manifest

Never hash a single `rtl_artifact.json` path. The source manifest expands:
ordered file list; per-file digest; include-dir realpaths; defines/undefines; top;
parameter overrides; generated-source producer + digest; library mapping; timescale
policy; blackbox/memory model; architecture freeze/ADR ids. The same manifest gives the
Xcelium/Jasper/Verilator compatibility view; backend-unsupported files are recorded
explicitly, never silently dropped.

Each run also emits `evidence_index.json` mapping artifact-id → path/digest/producer/
candidate/stage/schema/retention. Reports reference artifact ids, not raw path strings.

## 4. Three-fold completion evidence

A trustworthy dynamic result needs all three, independently:

1. **Process evidence** — per-phase rc, signal, timeout, tool realpath/version.
2. **Completion evidence** — compile/elaboration/simulation explicitly finished, result
   files exist, test ids consistent.
3. **Semantic evidence** — checker results, assertion/fatal counts, expected observations met.

The current harness relies only on log-regex + trailing `exit:N`; that is insufficient.
Runners must write a typed job report; parsers only transcribe tool-native results and
never infer facts that are absent.

## 5. Test verdict contract

Every simulation testbench emits a structured result on an independent channel (DPI, JSONL
writer, or strict marker protocol):

```text
BB_TEST_BEGIN test_id=<id> seed=<n> candidate=<id>
BB_CHECK name=<checker> status=pass count=<n>
BB_TEST_END verdict=pass errors=0 warnings=<n> sim_time_fs=<n>
```

The runner independently captures the process return code. `test_verdict=pass` requires
**all** of:

1. compile pass;
2. elaboration pass;
3. process return code 0;
4. no fatal/crash/license/tool-error marker;
5. exactly one `BB_TEST_BEGIN` and one `BB_TEST_END`, matching id/candidate;
6. watchdog not triggered;
7. checker error count 0;
8. required output artifact exists and its digest is readable.

`$finish` means simulation ended normally — it is **not** by itself a test pass.

**Marker-helper contract (record, do not steer)**: a `bb_test_end` (or any per-test
verdict-emitting task/function) MUST NOT call `$finish`/`$stop` — it records the verdict
and returns. Only the top-level suite orchestrator may end simulation. A `bb_test_end`
that `$finish`es on PASS silently terminates the suite after the first passing test,
hiding every later test (the WP-DRAM defect). `bb-generate-tb` Phase-3 structural lint
flags any such helper as HIGH; `all_declared_tests_executed` is the regression-side guard.

## 6. Anti-patterns (reproduced false-green — now permanent negative fixtures)

- Xcelium log `XCELIUM_RUN_COMPLETE / exit:0` with no verdict → must be `unknown/blocked`, not `valid=true`.
- Verilator log with `TEST PASS` then `Segmentation fault / exit:139` then trailing `exit:0` → must be `fail` (crash precedence).
- Fabricated 100% coverage text with no database and no verdict → `evidence error`, no synthetic `regression: pass`.
- Report with `tests=[]` + `coverage_waiver.authorized=true` → `blocked` (no `all([])` vacuous pass; no self-authorized waiver).
- Report whose `inputs[].path` do not exist or whose digests mismatch → `evidence error` / `stale/mixed blocker`.
