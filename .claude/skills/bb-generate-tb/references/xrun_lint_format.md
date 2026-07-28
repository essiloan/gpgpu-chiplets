# xrun / xmvlog Lint Output Format (cadence_harness)

Reference for `parse_tb_lint.py`. Replaces the verilator format reference.

## `xrun -lint -sv` output

Xcelium's `xrun -lint` runs `xmvlog` (compile) + `xmelab` (elaborate) in lint
mode. Diagnostics print as:

```
xmvlog: *E,SYNTM (rtl/src/alu.sv,42): syntax error near ';'
xmvlog: *W,UNUSED (rtl/src/fifo.sv,88): signal 'ptr' unused
xmelab: *E,SVDPI (tb/tb_top.sv,120): DPI import function not found
```

Format: `<tool>: *<sev>,<rule> (<file>,<line>) <msg>`

### Tool names

| Tool | Stage |
|------|-------|
| `xmvlog` | SystemVerilog compile (most TB errors here) |
| `xmelab` | elaboration (cross-module resolution, DPI) |
| `xmsc` | C/C++ (DPI / SCV) |
| `xrun` | wrapper / driver errors |
| `ncvlog` | legacy compile name (older Xcelium) |

### Severity

| Token | Meaning | blocks `lint_clean`? |
|-------|---------|----------------------|
| `*E` | Error | yes |
| `*W` | Warning | no (reported) |
| `*I` | Info | no (suppressed) |

### Common xmvlog rule IDs

| Rule | Meaning |
|------|---------|
| `SYNTM` | syntax error |
| `ILLPRX` | illegal pragma |
| `WIDTH` | width mismatch |
| `SV-NFIVC` | non-integer vector count |
| `ENO` | elaboration: instance not found |
| `RNGFIL` | range fill error |

## xrun `-lint` flags

```bash
xrun -lint -sv -64 -f file_list.f tb_top.sv
```

- `-lint` — lint mode (no simulation, compile + elaborate only).
- `-sv` — SystemVerilog mode.
- `-64` — 64-bit (required on modern hosts).
- `-xmlibdir <dir>` — compilation cache (writable). If omitted, xrun writes
  `INCA_libs/` into CWD, which fails on read-only dirs.
- `-f file_list.f` — RTL filelist (one path per line).
- `tb_top.sv` — TB top, appended after the RTL flist.

`xrun -lint` returns 0 even when warnings (`*W`) are present; only `*E` errors
produce a non-zero exit. The parser therefore keys off `*E` lines, not exit code.

## `-coverage` is NOT here

Coverage compile (`-coverage all`) belongs to `bb-invoke-xcelium`, not the lint
pass. The TB lint only checks compilability.
