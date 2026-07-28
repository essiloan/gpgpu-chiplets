# JasperGold checklint / xrun xmvlog Lint Output Format

Reference for `parse_lint.py`. Both engines' diagnostic formats are documented
here so the parser can be maintained without reading the EDA manuals.

## 1. JasperGold `-checklint` (primary)

JasperGold emits a finding block per diagnostic. The block layout:

```
#  --- Finding: 'F1' 'Error' 'width_mismatch' ---
#  File: rtl/src/alu.sv, Line: 42, Column: 12
#  Width mismatch: lhs[7:0] vs rhs[15:0]
```

Fields:
- **id** (`F1`) — finding counter, ignored by the parser.
- **severity** — `Error` / `Warning` / `Info`. Only `Error` is blocking.
- **rule** — third quoted token (e.g. `width_mismatch`). Falls back to
  `jaspergold` if absent.
- **File / Line / Column** — location. Column is optional.
- **message** — first non-header, non-`File:` line after the header.

JasperGold also has an older inline form (still printed by some versions):

```
*E,width_mismatch (rtl/src/alu.sv:42:12) Width mismatch: ...
*W,unused_signal (rtl/src/fifo.sv:88)    Signal 'ptr' is never read
```

`*E` = Error, `*W` = Warning, `*I` = Info.

### `checklint -category` categories

| Category | Catches |
|----------|---------|
| `syntax` | parse errors |
| `semantic` | undeclared signals, type mismatches |
| `width` | bit-width mismatches |
| `case` | full/parallel case violations |
| `latch` | inferred latches |
| `clock` | clock-tree issues, gated clocks |
| `reset` | reset domain / sync issues |
| `combinational_loops` | comb loops |
| `contention` | multiple drivers |
| `dead_code` | unreachable branches |

## 2. xrun / xmvlog fallback

When JasperGold is unavailable (no license, or no `top_module`), the driver
falls back to `xrun -lint -sv`. The Xcelium compiler (`xmvlog`) prints:

```
xmvlog: *E,SYNTM (rtl/src/alu.sv,42): syntax error near ';'
xmvlog: *W,UNUSED (rtl/src/fifo.sv,88): signal 'ptr' unused
```

Format: `<tool>: *<sev>,<rule> (<file>,<line>) <msg>`

- `<tool>` — one of `xmvlog` / `xrun` / `xmelab` / `xmsc` / `ncvlog` (all
  Xcelium compilers; `ncvlog` is the legacy name).
- `<sev>` — `E` (error) / `W` (warning) / `I` (info).
- `<rule>` — mnemonic, e.g. `SYNTM`, `WIDTH`, `ILLPRX`, `SV-NFIVC`.
- **note the comma** between file and line in xrun (unlike the colon in
  JasperGold inline). The regex in `parse_lint.py` handles both.

## 3. Severity → gating mapping

| severity | blocks `src_clean`? | reported? |
|----------|---------------------|-----------|
| Error    | yes                 | yes → `errors[]` |
| Warning  | no                  | yes → `warnings[]` |
| Info     | no                  | suppressed |

## 4. Fail-closed rule

If the engine log is non-empty but yields zero parsed diagnostics, the parser
returns `status="error"` (format mismatch). It never claims a clean pass from
unparseable output.
