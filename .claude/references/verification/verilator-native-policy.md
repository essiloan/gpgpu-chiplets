# Verilator Native Policy — IMC-free primary coverage engine

Status: reference
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §15.5

> Per ADR-009 (design_notes.md lines 69-77), Verilator 5.050 is the PRIMARY license-free
> coverage engine for `gpgpu_chiplets` while IMC is absent. This note fixes the native
> path, the separate build/run rc rule, crash precedence, the `verilator_coverage` flow and
> the scope limits.

## 1. Native path (policy assertion)

SOURCE: live probe 2026-07-12.

```text
/home/s8/.local/bin/verilator          # version 5.050
/home/s8/.local/bin/verilator_coverage  # version 5.050
```

The runner MUST invoke this explicit realpath and write it into tool evidence. If the first
`verilator` on PATH is a different binary, preflight blocks. Python invocations use the
Babel venv: `/home/s8/Babel/.venv/bin/python`.

## 2. Separate build and run return codes

Verilator has two distinct phases with independent exit codes:

1. **build/compile** — `verilator --cc/--binary ... ` then C++ compile/link;
2. **run** — executing the produced simulation binary with the C++ testbench.

Each phase records its own rc. A run rc must never be masked by a subsequent shell
command. The reproduced defect: the rendered shell saved `rc_sim` but ended with `echo`,
so the shell exited 0 and the parser did not read the phase rc.

## 3. Crash precedence over TEST PASS

SOURCE: live probe 2026-07-12. Given this log:

```text
Coverage: 100.0 %
TEST PASS
Segmentation fault
exit:139
VERILATOR_RUN_COMPLETE
exit:0
```

the current parser returns `valid=true / meets_target=true / tests=[{status:pass}]`. Correct
result is **fail**: a `Segmentation fault` / `exit:139` (or any nonzero phase rc) takes
precedence over any `TEST PASS` marker. `test_verdict=pass` requires a structured verdict
**and** rc0 on both phases (see evidence-model.md §5).

## 4. `verilator_coverage` flow

- Collect coverage through Verilator's officially supported flow into `coverage.dat`.
- `verilator_coverage` parses `coverage.dat` → text summary (`line/branch/toggle/expr/fsm : NN%`).
- Preserve provenance: `.dat` path/digest, annotation output, summary, compile flags,
  generated C++ harness and linked model — all folded into the candidate manifest.
- These are REAL measured metrics, not a functional-only fallback.

## 5. Scope limitations

Verilator provides a high-throughput fast loop and real code coverage, but it is NOT an
automatic substitute for full-system Xcelium/Jasper:
- backend scope must be annotated; unsupported SystemVerilog semantics must not be silently downgraded;
- Verilator line/toggle metrics are kept per-backend and never merged into an Xcelium/IMC denominator;
- for `gpgpu_chiplets`, Verilator is the primary coverage engine (ADR-009) but full-system
  authoritative dynamic simulation still belongs to Xcelium under the profile;
- use it for leaf/wrapper fast loops and independent code-coverage feedback.

SOURCE for scope/coverage semantics: Verilator official docs (overview + coverage guide).
Capability boundary — the profile decides where Verilator is authoritative.
