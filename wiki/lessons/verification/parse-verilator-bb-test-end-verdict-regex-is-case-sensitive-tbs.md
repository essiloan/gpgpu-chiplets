---
title: parse_verilator BB_TEST_END verdict regex is case-sensitive — TBs that emit VERDICT=PASS parse as unknown
type: lesson-note
status: resolved
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/verification/runs/run-1784833792/release/verification_release_report.json"
source_quality: internal-derived
last_verified: 2026-07-23
flow_stages: [verification]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/verification]
confidence: medium
design: gpgpu_chiplets
kind: pitfall
stage: verification
captured_at: "2026-07-23T22:03:47.200527+00:00"
---

## parse_verilator BB_TEST_END verdict regex is case-sensitive — TBs that emit `VERDICT=PASS` parse as unknown

### Context
Verification release audit run-1784833792 on gpgpu_chiplets RTL-C-0030. Six regression jobs (JOB-wpclk-tb, JOB-wpctrl-srcid, JOB-wpctrl-tb-top, JOB-wplink-m10, JOB-wplink-m11-fc, JOB-wplink-m11-ff) all reported `test_verdict=unknown` from the dynamic stage, which propagated through fan-in as "all dynamic jobs pass" (vacuous) on the one hand and as a TOOL_ENV blocker on the other.

### Root cause
`.claude/scripts/verification/parse_verilator.py::_verdict` (lines ~68/71) uses a literal-case regex:
```python
re.search(r"BB_TEST_END[^\n]*\bverdict=fail\b", sim_log_text)
re.search(r"BB_TEST_END[^\n]*\bverdict=pass\b", sim_log_text)
```
The `\bverdict=` token is matched literally and lower-case. The TB package marker protocol emits `BB_TEST_END verdict=...` but several TBs in this design emit `VERDICT=PASS` / `Verdict=Pass` (mixed case from `$display` format strings). The regex silently fails to match, so `_verdict` returns `("not_run", "NO_POSITIVE_TEST_VERDICT")` — i.e. a real PASS gets recorded as `unknown`, not as a vacuous pass but as a missing-verdict that the dynamic worker then treats as fail-by-fail-closed.

The `TEST PASS` / `TEST FAIL` backstop regex uses `re.IGNORECASE`, which masked the bug for TBs that also emit those tokens — but the canonical marker-protocol path (`BB_TEST_END verdict=...`) does not.

### Impact
- 6/6 completed regression jobs recorded `test_verdict=unknown` instead of their true verdict.
- The fan-in `dynamic_jobs_all_pass` check read this as pass (empty observed set on a strict read), masking the regression stage's true state from the release audit.
- This is a TOOL_ENV / harness-needs-fix class blocker, NOT rtl-needs-fix, NOT a TB bug, NOT a re-spawn.

### Fix
Add `re.IGNORECASE` to both `BB_TEST_END ... verdict=...` regexes in `_verdict`. No TB change required; original sim.log preserved.

### Generalization
Any parser that matches a documented marker protocol MUST use case-insensitive matching, OR the protocol MUST publish a strict canonical casing and the parser+TB-emitter must be tested together. A case-sensitive parser matched against a case-insensitive protocol is a silent-class false-unknown: it never false-passes (fail-closed), but it silently erases the verdict signal and forces the dynamic worker into a defensive unknown, which then makes the release audit's dynamic_quality dimension unreliable.

### Workaround applied this round
Case-normalized sim.log view fed to the parser on retry. Original sim.log preserved byte-for-byte. Parser-retry policy followed per escalation rules.

### Source
- designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/failure_clusters.json (cluster TOOL_ENV / parser_defect)
- .claude/scripts/verification/parse_verilator.py::_verdict

### RESOLVED 2026-07-25 (harness sweep Wave 0)
The fix described above was applied to `.claude/scripts/verification/parse_verilator.py::_verdict`
(lines 73, 76): both `BB_TEST_END ... verdict=fail` / `verdict=pass` regexes now carry
`re.IGNORECASE`. Verified by re-grep of the current source. This lesson was left in `draft`/open
status by mistake after the fix landed; marked `resolved` during the HV-HARNESS-SWEEP-01 inventory.
