# JasperGold FPV Policy — verified formal invocation contract

Status: reference
Last updated: 2026-07-12
Authority: `doc/cadence_harness/bba-guru-verification-audit-and-optimization-development-plan.md` §15.4

> Jasper FPV app and license ARE available on this box. The current harness invocation is
> wrong, not the tool. This note fixes the verified command family, the official Tcl order,
> the two reproduced failure modes, proxy sanitation, and the full per-property status set.

## 1. Verified invocation

SOURCE: live smoke — JasperGold `2026.03 FCS`, verified 2026-07-12.
Ran the installed FPV example after proxy sanitation.
Capability evidence — **NOT a fixed project command**.

```text
jg -fpv -batch -no_wait -proj <isolated-project-dir> -tcl <script.tcl>
```

E0 result on the installed `FPV_verilog_sva_example.tcl`: `jasper_papp` checked out,
10/10 assertions proven, 63/63 covers covered, 0 unknown, 0 error, session rc=0.

## 2. Official Tcl order

SOURCE: installed FPV example (`FPV_verilog_sva_example.tcl`), 2026.03. Capability evidence.

```tcl
analyze -verilog <rtl files>
analyze -sva     <property files>
elaborate -top   <top>
clock <clk>
reset <reset expression>
get_design_info
prove -all
report
```

Rules:
- clock/reset come from the compiled contract — never guess a `.clk/.rst_n`.
- `-f` is used only for its true file-list semantics; do not pass a file list as a Tcl
  script or vice versa.
- The formal source manifest separates RTL, properties, bind and include.
- Jasper process rc=0 still requires validating analyze/elaborate/prove reports and the
  expected property set.

## 3. Why the current path fails (reproduced 2026-07-12)

| Current construct | Live result | Fix |
|-------------------|-------------|-----|
| `jaspergold -worker_thread 1 -f <list> -tcl <deck>` | `Unrecognized switch "-worker_thread"` | drop `-worker_thread`; use `jg -fpv -batch -no_wait` |
| Tcl begins with `clear` in a fresh session | `No design modules are defined` then exit | do NOT `clear` before any design is analyzed |

`-worker_thread` is rejected by 2026.03. A fresh-session `clear` runs before any design
exists and aborts, so downstream `read_file/include/check_cov/report_properties` never
execute meaningfully.

## 4. Proxy sanitation

Lowercase proxy environment variables interfere with the Jasper session-server. The runner
sanitizes proxy env **only inside its own subprocess environment**, records the non-sensitive
policy, and never modifies the user's global shell. This sanitation is what allowed the
installed example to check out the app and license cleanly.

## 5. Full per-property status set

A per-property result is one of:

```text
proven | falsified | covered | unreachable | undetermined |
bounded | vacuous | disabled | not_run | tool_error
```

Gate rules:
- `must_prove=true` is satisfied **only** by `proven`.
- a cover goal is satisfied **only** by `covered`.
- never report `proven_count` alone — always keep the full-set denominator.
- any newly added assumption must change the candidate or be a reviewed decision.
- long runtime is never a reason to convert `undetermined` into `proven`.

## 6. Formal parser negatives (required fixtures)

invalid option; no license; no top; zero properties; all disabled; undetermined;
bounded-only; vacuous; counterexample present; report stale; process rc nonzero. Each must
resolve to a typed non-pass status, never a fabricated proof.

## 7. Preflight beyond version

`VERSION_MISMATCH` is not the only preflight. `bba-verif-env` must additionally smoke:
app selection (`-fpv`), `-batch`/headless, license checkout, proxy policy, and at least one
toy property reaching `proven`. Website capability or historical wiki notes never substitute
for this per-candidate capability manifest.
