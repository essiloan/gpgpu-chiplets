# Icarus Verilog Native Policy — small directed smoke only

Status: reference
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §15.6

> Icarus is available as a native `s8` tool for small, supported directed smokes. It is NOT
> equivalent to Xcelium for SystemVerilog, SVA, coverage or timing semantics, and never
> closes a system requirement.

## 1. Native path (policy assertion)

SOURCE: live probe 2026-07-12.

```text
/home/s8/.local/bin/iverilog   # version 13.0
/home/s8/.local/bin/vvp        # runtime, version 13.0
```

If a profile uses Icarus, the runner MUST call these explicit realpaths and record
`iverilog` + `vvp` realpath/version in the tool manifest. Python invocations use
`/home/s8/Babel/.venv/bin/python`.

## 2. Allowed use

- supported Verilog / limited SystemVerilog syntax;
- small directed smoke checks and quick sanity;
- structured verdict + rc0 required exactly as for any other backend (evidence-model.md §5).

Only a profile that explicitly allows Icarus may back a job with it (see profile-authoring.md).

## 3. Not equivalent to Xcelium

Icarus is not a signoff backend. It does NOT provide equivalents to Xcelium's:
- full IEEE 1800 SystemVerilog semantics;
- SVA assertion semantics;
- coverage model (`cov_work`, functional/line/branch/toggle/expr/fsm);
- timing / SDF gate-level semantics.

Any unsupported feature is a **capability mismatch**, not a PASS. A green Icarus smoke never
substitutes for an Xcelium/Jasper signoff requirement and never closes a SYS requirement.

## 4. Build / run rc

Like Verilator, Icarus separates compile (`iverilog`) from run (`vvp`); each phase records
its own return code. A trailing shell command must never mask a phase rc.
