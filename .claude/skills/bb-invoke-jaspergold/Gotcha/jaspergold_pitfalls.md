# JasperGold Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-jaspergold` and their fixes.

## 1. Everything returns `unknown` — state space explosion

**Cause:** Formal proof hit the time/depth ceiling; the engine couldn't exhaust the state space.
**Fix (in order of cost):
1. Raise `--prove-timeout` (cheap, bounded gain).
2. Add **abstraction**: cut datapath registers via `abstract` / register-slicing on counters /
   memories so the engine only reasons about control.
3. Constrain inputs (`assume`) to narrow legal behavior.
4. Split a single huge property into per-bit / per-bank sub-properties.
Skill returns `unknown[]` for these → `bba-guru-verification` retries with abstraction (max 3 iter).

## 2. CDC: `set_clocks` missing a domain → false "all clean"

**Cause:** If a clock domain isn't declared, JasperGold CDC silently treats its crossings as
intra-domain and reports zero violations.
**Fix:** `--clock-domains` MUST list every domain in the MAS `clock_plan`. The renderer emits one
`set_clocks` per domain. Cross-check the violation count against bb-check-cdc's AST heuristic —
if CDC reports 0 but AST found candidates, a domain was missed.

## 3. CDC: reset polarity wrong → spurious violations on every sync flop

**Cause:** `set_clocks -reset "rst_n"` with an actually-active-high reset (or vice versa) makes
the synchronizer look uninitialized.
**Fix:** Confirm reset polarity in MAS. ASAP7 convention is active-low (`rst_n`); the renderer
defaults to `rst_n` per domain — override via the clock_domains file if the design differs.

## 4. `falsified` on a property the designer "knows" is correct

**Cause:** Property under-constrained — no `assume` guards on inputs, so the prover found an
illegal-input counterexample that can't occur in real use.
**Fix:** Look at the counterexample waveform (JasperGold writes a `.wdb` / FSDB). If inputs are
outside legal range, add `assume` constraints. Do NOT delete the property — the CE is real.

## 5. `vacuous` verdict ignored

**Cause:** Property proved but never triggered (reset held it, or enable never asserted). This
often hides a dead-code bug or a stuck-always-false enable.
**Fix:** parse flags `vacuous` into `unknown[]` for review. Trace the enable condition — if it's
never true, the surrounding logic is dead.

## 6. License checkout fails / hangs

**Cause:** `JasperGold` feature not in the license bundle, or all seats busy.
**Fix:** `lmstat -a -c $CDS_LIC_FILE`. Skill classifies as `LICENSE_CHECKOUT_FAILED` →
`escalate-user`.

## 7. `read_file` fails — file_list has absolute/relative path issues

**Cause:** JasperGold resolves `-f file_list.f` paths relative to CWD, not the file's location.
**Fix:** bb-find-module-deps emits absolute paths or paths from repo root; run jaspergold from
the design root. The runner uses `bash -lc` with the design's CWD.

## 8. `-worker_thread` too high → memory thrash

**Cause:** Spawning one engine per property × N threads on a loaded box.
**Fix:** Cap `--worker-threads` to ≤ nproc/2 if memory is tight. More threads ≠ faster when RAM
is exhausted.

## 9. CDC report says 0 violations but AST heuristic (bb-check-cdc) flagged crossings

**Cause:** Either a domain was missed (#2), or the synchronizer is structurally present but not
recognized (e.g. a hand-coded 2ff not using the 2ff-sync CBB naming).
**Fix:** Compare against bb-check-cdc output. If a crossing was flagged but CDC cleared it,
verify the synchronizer instantiation name matches the CBB the design intends.

## 10. `prove -all` over a model with an unbounded counter

**Cause:** A free-running 64-bit counter makes the state space infinite — proof never converges.
**Fix:** `abstract` the counter (treat as input) or bound it with `assume (count < N)`.
