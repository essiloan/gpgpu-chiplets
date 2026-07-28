#!/home/s8/Babel/.venv/bin/python
"""Build per-requirement monotone 8-state closure records from the evidence.
NO requirement is auto-closed: all three TIER_P coverage metrics are below profile
targets (coverage_observed=false system-wide), and formal proven_count=0 (13/13
canonical must_prove not_run)."""
from __future__ import annotations
import json, sys
from pathlib import Path

RUN = Path(sys.argv[1])
plan = json.load(open(RUN/'contract'/'verification_plan.json'))
dfanin = json.load(open(RUN/'regression'/'dynamic_fanin.json'))
ffanin = json.load(open(RUN/'formal'/'formal_fanin.json'))

# Per-WP job pass/fail from dynamic_fanin.wp_breakdown
wpb = dfanin['wp_breakdown']
wp_any_pass = {
  'WP-CLK':  wpb['WP-CLK']['passed']>0,
  'WP-CTRL': wpb['WP-CTRL']['passed']>0,
  'WP-LINK': wpb['WP-LINK']['passed']>0,
  'WP-COMPUTE': False,   # blocked, 0 jobs
  'WP-DRAM': False,      # blocked
  'WP-SYS': False,       # blocked
}
wp_executed = {
  'WP-CLK': wpb['WP-CLK']['passed']+wpb['WP-CLK']['failed']>0,
  'WP-CTRL': wpb['WP-CTRL']['passed']+wpb['WP-CTRL']['failed']>0,
  'WP-LINK': wpb['WP-LINK']['passed']+wpb['WP-LINK']['failed']>0,
  'WP-COMPUTE': False,
  'WP-DRAM': False,
  'WP-SYS': False,
}

# System-wide: all 3 TIER_P coverage metrics below profile targets → no coverage_observed.
cov_observed_system = False
# Formal: proven_count=0 of 13 canonical must_prove → no formal proof.
formal_proven = (ffanin.get('proven_count',0) > 0)

NON_DYNAMIC = {'architecture','review','dft','ppa','pkg','kpi','coverage'}

records = []
classification = {'VERIFIED':0,'EXECUTED_PENDING_COVERAGE':0,'TYPED_DEFERRED':0,'BLOCKED':0}
for r in plan['requirements']:
    rid = r['req_id']; owner = r.get('evidence_owner','dynamic'); wp = r.get('work_package','?')
    method = r.get('verification_method','')
    uses_formal = 'formal' in method
    executed = wp_executed.get(wp, False)
    any_pass = wp_any_pass.get(wp, False)

    # Monotone gates — all start false; we set the rung they actually reached.
    mapped=True; implemented=True; asset_impl=True  # plan in-scope-mapped + RTL released
    g_executed = executed
    g_passed = any_pass  # a WP with >=1 passing job gives passed for its dynamic reqs
    g_cov = cov_observed_system
    g_reviewed = False
    g_closed = False

    # Owner boundary: non-dynamic owners cannot close via dynamic regression.
    # Formal-owned reqs: formal proven=0 → passed_or_proven stays false.
    if owner in NON_DYNAMIC:
        # architecture/review/coverage-owned: need their own external evidence (none this round)
        g_executed = False; g_passed = False
        cls = 'BLOCKED'
        closure_state = 'BLOCKED_NO_OWNER_EVIDENCE'
    elif owner == 'formal':
        # formal must_prove not_run (proven=0)
        g_executed = False  # formal lane did not prove
        g_passed = False
        cls = 'TYPED_DEFERRED'
        closure_state = 'TYPED_DEFERRED_FORMAL_PROVEN_0_OF_13'
    elif owner == 'dynamic':
        if not executed:
            # TB-blocked WP
            cls = 'BLOCKED'
            closure_state = 'BLOCKED_TB_DEFECT_NO_EXECUTION'
        elif not any_pass:
            # WP executed but all jobs FAILED (e.g. WP-CLK 0/1 pass)
            cls = 'BLOCKED'
            closure_state = 'BLOCKED_TEST_FAILED'
        elif not cov_observed_system:
            # executed + passed but coverage below target
            cls = 'EXECUTED_PENDING_COVERAGE'
            closure_state = 'EXECUTED_PENDING_COVERAGE'
            g_reviewed = False  # monotone: cannot be reviewed while coverage_observed=false
        else:
            cls = 'VERIFIED'
            closure_state = 'VERIFIED'
            g_reviewed = True; g_closed = True
    else:
        cls = 'BLOCKED'; closure_state = 'BLOCKED_UNKNOWN_OWNER'

    rec = {
        'req_id': rid,
        'mapped': mapped,
        'implemented': implemented,
        'verification_asset_implemented': asset_impl,
        'executed': g_executed,
        'passed_or_proven': g_passed,
        'coverage_observed': g_cov,
        'reviewed': g_reviewed,
        'closed': g_closed,
        'owner': owner,
        'evidence_ids': [],
        'work_package': wp,
        'closure_state': closure_state,
        'classification': cls,
    }
    records.append(rec)
    classification[cls] += 1

out = {
  'requirements': records,
  'classification_totals': classification,
  'system_coverage_observed': cov_observed_system,
  'system_coverage_note': 'All 3 TIER_P metrics (line 68.5%/branch 67.8%/toggle 16.2%) below profile targets 90/80/70 -> coverage_observed=false system-wide',
  'formal_proven_count': ffanin.get('proven_count',0),
  'formal_denominator': ffanin.get('denominator',0),
  'wp_executed_map': wp_executed,
  'wp_any_pass_map': wp_any_pass,
}
Path(RUN/'coverage'/'work'/'closure_records_input.json').write_text(json.dumps(out, indent=2))
print('classification:', classification)
print('total:', len(records))
