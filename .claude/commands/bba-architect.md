---
description: Run bba-architect on a design idea. Coordinates bba-arch-* workers (contract → prd → system ∥ module → integrator → static → review → release) with three durable user gates, ending in a ready-for-rtl handoff (cadence_harness).
argument-hint: <design-name-or-free-form-idea>
---

Spawn the `bba-architect` coordinator sub-agent (definition: `.claude/agents/bba-architect.md`).

If `$ARGUMENTS` is empty, ask the user for: design name, interface protocol(s), target frequency,
clock/reset domains, target PDK (default ASAP7). Then pass `$ARGUMENTS` (or the gathered fields) to
the coordinator.

The coordinator runs the control plane only (no Write/Edit): it drives preflight + the deterministic
architecture spine (`.claude/scripts/architecture_*.py`), dispatches the disjoint work-DAG across the
eight `bba-arch-*` workers, persists the three durable user gates (PRD / ARCH / MAS), routes findings,
and requests a deterministic release. The workers produce `designs/<name>/{PRD.md, arch_spec/, mas/}`
(promoted exact-byte at release), ending with a `ready-for-rtl` handoff that points to `/bba-guru-rtl`.

On failure: report the error summary to the user; do NOT auto-retry. Per the iteration policy, the
coordinator pauses and asks before each re-review round. Suggest `/bb-list-issues` to inspect any
`arch-needs-fix` / `escalate-user` handoff opened.
