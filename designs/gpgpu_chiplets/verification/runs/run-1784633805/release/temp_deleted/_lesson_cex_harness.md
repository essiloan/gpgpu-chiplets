## Symptom
Two must-prove assertions in the WCOMPLETION formal partition (`P_ALLOC_SINGLE_ARM`,
`g_gbind[0].genblk1.GBIND_LEMMA_0`) produced counterexamples at cex depth ~4099 — exactly the
DRAM INIT-wall depth. A naive read blames the RTL. Both are actually verification-owned
harness/property bugs, proven so by an already-PROVEN sibling property.

## Root cause pattern
- `GBIND_LEMMA_0` = MODEL_BUG: a ghost 1-cycle phase in the bind lemma. The combinational
  `P_ALLOC_GHOST_BIND` is PROVEN, so the failing lemma is a modeling artifact, not an RTL defect.
- `P_ALLOC_SINGLE_ARM` = PROPERTY_BUG: it asserts `$onehot0` over the RAW pre-arbitration demand
  vector instead of the post-arb grant. The sibling `P_ALLOC_NO_LIVE_REUSE` is PROVEN.

## Rule
When a must-prove assertion CEXes at the INIT depth wall AND a semantically adjacent property is
already PROVEN, suspect the property/lemma before the RTL. Confirm by comparing the failing
assertion's cone against the proven sibling. A CEX with `no VCD persisted-interrupt` at the depth
wall is a strong tell of an interrupted/undetermined proof, not a real trace.

## Do NOT
Do not auto-classify a depth-wall CEX as a legal RTL defect, and do not auto-waive it. It requires
explicit user-gate adjudication with the owner (formal harness) and a re-scope/re-prove, or a legal
distinguishing trace.
