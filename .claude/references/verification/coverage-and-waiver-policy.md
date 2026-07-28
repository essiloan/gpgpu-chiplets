# Coverage and Waiver Policy — four-layer gate, exclusion vs waiver

Status: reference (proposed target architecture)
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §11.5, §11.6

> A percentage is a derived metric, not a gate. Coverage closure is a four-layer decision,
> exclusion and waiver are separate concepts, and waivers live in an EXTERNAL ledger that a
> report author can never self-authorize.

## 1. Four-layer coverage gate

The coverage gate is composed of four independent layers:

1. **Plan closure** — do the required testpoints have implemented/executed/passed evidence?
2. **Functional + assertion coverage** — covered denominator of explicit bins/properties.
3. **Code coverage** — line/branch/toggle/FSM/expression, per scope and backend.
4. **Requirement closure** — does each requirement's evidence satisfy its owner-specific rule?

Recommended gate expression (a percentage alone can never override a critical-hole count):

```text
required_tests_failed == 0
required_tests_not_run == 0
critical_testpoints_uncovered == 0
must_prove_not_proven == 0
critical_requirements_open == 0
metric_targets_met_or_approved_waiver == true
evidence_integrity_errors == 0
```

## 2. Metric record — never a bare percentage

Each metric carries numerator/denominator, scope, backend and database digest:

```json
{
  "metric_id": "line:top/u_ctrl",
  "kind": "line",
  "backend": "verilator",
  "tool_version": "5.050",
  "scope": "gpgpu_chiplet_top/u_ctrl",
  "covered": 917, "total": 1000, "excluded": 23, "effective_total": 977,
  "value_pct": 93.8588,
  "database_digest": "sha256:...",
  "exclusion_ids": ["EXC-..."],
  "status": "below_target"
}
```

Required fields: numerator (`covered`), denominator (`total`/`effective_total`), backend,
scope. Metrics from different backends (e.g. Verilator vs Xcelium/IMC) are never summed into
one denominator — mixing backends is a schema/merge blocker.

## 3. `gpgpu_chiplets` targets and denominator policy

Targets (SOURCE: `mas/verif_plan_seed.md` §7 + ADR-009):
- line ≥ 90%, branch ≥ 80%, toggle ≥ 70%;
- expression + FSM coverage on FSM-bearing modules (M03/M06/M08/M11/M14/M16/M17/M18).

Denominator is reported two ways (both land in `test_report.json`):
1. **Project-level** — includes everything; line/branch will be low because frozen-core
   internals are not instrumented.
2. **Included-synthesizable-wrapper/integration-logic** — EXCLUDES frozen GPGPU core
   internals (287 modules, read-only per SYS-021/031/058). The ≥90/≥80/≥70 targets apply
   to this denominator.

The frozen-core internal gap is closed only by Ventus-side tests, which are out of scope
for this harness.

## 4. Exclusion vs waiver — separate concepts

- **Exclusion** — remove non-executable, tool-generated, constant-folded or out-of-scope
  objects from a metric denominator. Requires a technical rationale and a reviewer.
- **Waiver** — allow promotion despite a known unmet requirement, within a limited scope
  and time. Requires a risk acceptor, expiry and a remediation plan.

`unreachable` must be backed by formal proof, structural analysis or an architecture
invariant — "random regression did not hit it" is never `unreachable`. The coverage worker
may only propose exclusion/waiver candidates; it can never approve its own.

## 5. External waiver ledger (no self-authorization)

Neither exclusion nor waiver may be implemented by a `coverage_waiver.authorized: true`
field inside the report. That field is removed from the report schema. Waivers live in an
external ledger the release validator queries:

```yaml
waiver_id: VRF-WVR-0007
kind: coverage-waiver
scope:
  candidate_id: "..."
  metric_ids: ["toggle:top/u_debug"]
reason: "..."
risk: "..."
approver: "named-human-or-policy-id"
approved_at: "..."
expires_at: "..."
compensating_evidence: ["..."]
status: approved
```

Every waiver requires: external waiver id, approver allowlist, scope/object/metric,
expiry/review date, evidence/rationale digest, and a rule forbidding waiving required
functional bins. The report author cannot add an `authorized` field to bypass the gate.

## 6. Reproduced false-green (permanent negative)

SOURCE: live probe 2026-07-12. A report with functional/line/branch/toggle all 0,
`tests=[]`, and `coverage_waiver.authorized=true` currently yields `pass=true, 6/6 checks`.
Root causes: a boolean waiver bypassing four coverage checks, and Python `all([])`
returning true. Both are permanent Stage-0 regression fixtures.
