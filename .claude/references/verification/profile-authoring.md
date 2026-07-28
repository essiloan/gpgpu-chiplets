# Verification Profile Authoring — the single threshold/method authority

Status: reference (proposed target architecture)
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §11.1

> `verification_profile` is the **single source of truth** for every threshold, required
> backend, required evidence, formal policy, coverage scope, waiver policy and project
> methodology. Agents, commands, skills and parsers must **not** embed 100/95/90 or any
> other number. A hardcoded threshold anywhere is a bug against this file.

## 1. Why a single authority

The audit found at least three conflicting threshold sets in the current harness:

| Source | functional | line | branch | toggle |
|--------|-----------:|-----:|-------:|-------:|
| agent/gate/synthesis-entry prose | 100 | 100 | 95 | 90 |
| generator/template legacy defaults | 90 | 90 | 85 | 80 |
| `gpgpu_chiplets` seed §7 (wrapper code target) | — | 90 | 80 | 70 |

When numbers live in prose, templates and parsers, they drift. The refactor moves all of
them into `verification_profile.schema.json`-validated profile data. The plan compiler
reads the profile; on any threshold conflict between profile and design inputs it returns
`BLOCKED_INPUT` and lists the sources — it must never silently pick max or min.

## 2. Profile catalog (proposed)

| Profile | Use | Dynamic | Formal | Coverage gate |
|---------|-----|---------|--------|---------------|
| `unit-fast` | single-module fast iteration | native Verilator, optional Icarus sanity | targeted, optional | package target, not system release |
| `block-cadence` | block signoff candidate | Xcelium required | must-prove set required | functional/code/assertion profile |
| `subsystem-cadence` | chiplet/subsystem integration | Xcelium multiseed | protocol/control formal | interface + CDC + scenario closure |
| `system-gpgpu-no-uvm` | current `gpgpu_chiplets` | Xcelium directed + scoreboard + SVA | Jasper required for must-prove | SYS plan + E2E + scoped code metrics |
| `legacy-strict` | `chiplet_example` byte-compat | as inherited | as inherited | 100/100/95/90 |
| `synth-handoff` | entry to synthesis | accepted system-profile evidence | required formal, zero blocker | exact release contract |

Icarus/Verilator are the `s8` native tools; a profile must explicitly allow them before
they can back a job. They never auto-substitute for an Xcelium/Jasper signoff requirement.

## 3. `system-gpgpu-no-uvm` (the active project profile)

The authoritative profile for `gpgpu_chiplets`. Frozen per ADR-009 (design_notes.md
lines 69-77).

Method (frozen — NOT UVM):
- SystemVerilog module/interface-based TB — no UVM class hierarchy;
- directed scenario + constrained parameter sweep;
- cycle/transaction scoreboard;
- protocol monitor/checker;
- SVA dynamic bind + JasperGold FPV;
- **Verilator 5.050 is the PRIMARY license-free coverage engine** (line/branch/toggle/expr/fsm);
- **Xcelium `cov_work` is SECONDARY** — used when IMC is available (IMC is NOT on PATH 2026-07-12);
- coverage kept per-backend — Verilator line/toggle is never merged into an Xcelium/IMC denominator.

Thresholds (denominator EXCLUDES frozen GPGPU core internals — see coverage-and-waiver-policy.md):
- line ≥ 90%
- branch ≥ 80%
- toggle ≥ 70%
- expression + FSM coverage collected on all FSM-bearing modules (M03/M06/M08/M11/M14/M16/M17/M18).

Formal: JasperGold FPV must **prove** the must-prove set (R-AXI-CHANNEL / R-CTRL-INGRESS /
R-CMD-ATOMIC / R-HIPI-REPLAY / R-SRC-ID-REMAP / R-EXACTLY-ONCE). `must_prove=true` is
satisfied only by per-property status `proven`.

A future UVM profile requires an ADR reversal (banned-feature-list change) and a **new**
profile — it is never a default upgrade inside the agent prompt.

## 4. `legacy-strict` (chiplet_example byte-compat)

Retained only for `designs/chiplet_example` backward compatibility. Thresholds:
line = 100, branch = 100 (or ≥95 per legacy prose — pin exact value in profile data),
toggle = 95, functional = 90. This profile exists to reproduce the historical gate
behavior of the pre-refactor example, not to gate new work. New designs must select a
`*-cadence` or `system-*` profile, never `legacy-strict`.

## 5. Authoring rules

- One profile per design run; the profile id is part of `verif_candidate_id`.
- Profiles validate against `verification_profile.schema.json` with `additionalProperties=false`.
- A profile declares: thresholds, required backends, required evidence kinds, formal policy
  (must-prove/cover sets), coverage scope + denominator policy, exclusion/waiver policy,
  methodology tag (e.g. `method=directed_sva_scoreboard_no_uvm`).
- Changing any profile field changes `verif_candidate_id` — prior results become stale.
- No parser, template, command or agent may override a profile value at runtime.
