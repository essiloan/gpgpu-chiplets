---
title: jaspergold-per-property-time-limit-not-enforced-needs-external-wall-clock-watchdog
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/verif_formal_report.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/tool-recipe, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: tool-recipe
stage: verification
captured_at: "2026-07-21T21:32:51.178949+00:00"
correlation_id: run-1784662084
---

---
stage: verification
design: gpgpu_chiplets
kind: pitfall
title: "JasperGold per-property time_limit not strictly enforced — wrap with external wall-clock watchdog"
date_captured: 2026-07-22
run_tag: run-1784662084
rtl_candidate: RTL-C-0021
source_artifact: designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/verif_formal_report.json
keywords: [jaspergold, formal, time_limit, wall_clock, watchdog, kill, fpv]
---

## Symptom (observed 2026-07-22, RTL-C-0021 round)

`fpv.tcl` set `set_per_property_time_limit 120s`, but:

- **WCMR1** `P_ALLOC_NO_LIVE_REUSE` ran 3300+ trace attempts over **1537+ s** (25+ min, 12× the
  per-property limit) before being wall-clock-killed.
- **WCOMPLETION** proof loop on 924 properties slowed to 4 s/prop average; some props exceeded
  the 120 s limit without JasperGold aborting.

The `set_per_property_time_limit` directive in JasperGold 2026.03 (jasper_papp license) is
**not strictly enforced** for difficult properties — the engine keeps spawning abstraction /
multi-phase threads and trace attempts past the limit. There is no built-in wall-clock kill.

## Impact

Verification round is BLOCKED at the formal lane because proofs run unbounded. The harness
cannot make fail-closed progress within a usable wall-time.

## Fix (binding for future rounds)

**Always wrap every JasperGold invocation in an external wall-clock watchdog** in
`rtl_job_runner.py` (or the formal worker's driver script):

```bash
# Inside the job config:
#   "timeout_s": 1800   (30 min HARD wall-clock cap)
# rtl_job_runner enforces this via SIGTERM at timeout_s; SIGKILL at timeout_s+30.
```

Set the wall-clock to ~10× the per-property limit × the number of properties, with a hard
cap. For WCOMPLETION (924 props × 120 s/prop = 30 k s theoretical): use a 30 min cap and
ACCEPT partial harvest from jg.log.

Do NOT rely on `set_per_property_time_limit` alone.

## Lessons for the harness

1. **`jasper_papp` license does NOT enforce `set_per_property_time_limit` strictly.** Treat it
   as advisory; the harness must enforce the wall-clock externally.
2. **For difficult properties (P_ALLOC_NO_LIVE_REUSE, G_BIND lemmas), set a strategy** (e.g.
   `set_engine_mode {Hp N Tri}` + bounded k-induction depth) rather than relying on time-limit.
3. **Always harvest partial results from `jg.log`** after wall-clock kill — the log records
   `Starting proof for property "..."` and either `proven` / `cex` / `Stopped processing
   property` (time-limited) for each prop. These are machine-readable and yield a real
   per-property status set even when the run is terminated.
4. **Wall-clock kill must clean up**: kill jg_console AND jg_proof (worker) AND jg_bridge;
   archive (mv, never rm) the dead-PID `Practical_Training.NNN.lock` files in the jg project
   dir to avoid stale-lock confusion on the next round.

## Repro

- Candidate: RTL-C-0021 (M13 changed; M14/M15 unchanged from RTL-C-0020)
- Run: `run-1784662084`
- WCMR1: P_ALLOC_NO_LIVE_REUSE — 3300+ trace attempts, 1537+ s, UNDETERMINED at wall-clock kill
- WCOMPLETION: 924 props, 668 proofs started in 60 min, 460 PROVEN + 59 covered + 403
  undetermined + 2 carried-forward falsified; wall-clock-killed at 60 min
