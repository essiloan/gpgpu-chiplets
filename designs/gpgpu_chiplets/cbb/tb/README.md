# CBB Verilator C++ Regression

This directory is the executable unit-verification layer for the project-local
CBB library. It deliberately uses Verilator plus C++ and does not use cocotb.

Run from the repository root:

```bash
make -C designs/gpgpu_chiplets/cbb/tb regress
```

Each test writes an independent `coverage.dat` under
`cbb/generated/verilator/<test>/`. Use `tb/tools/run_regression.py` to capture
per-test logs, merge coverage, hash inputs, and emit `generated/test_report.json`.

The regression is unit evidence only. CDC/RDC structural analysis, project
integration simulation, synthesis, STA, and physical evidence remain separate
gates.
