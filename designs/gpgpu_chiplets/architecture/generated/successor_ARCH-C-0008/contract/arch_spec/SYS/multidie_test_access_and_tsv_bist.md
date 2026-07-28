---
title: "Multidie Test Access & TSV BIST (IEEE 1838-like; 6-die chain; 16-bit FPP)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "dfx_test_access.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §IEEE 1838-like multi-die stack access"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-014, SYS-060"
owning_sys_ids: [SYS-014, SYS-060]
owner_role: dft_owner
verification_method:
  - "stack topology/bypass tests"
  - "TSV continuity/short/loopback patterns"
  - "collateral audit (DWR/SCM/FPP descriptions)"
  - "pre/partial/post-stack test access simulation"
implementation_status: authoritative (architecture-like)
evidence_status: architecture-target (no compliance claim without full collateral)
---

# Multidie Test Access & TSV BIST (M18)

> **Evidence-boundary qualifier (2026-07-12 G3 Round B)**: "IEEE 1838-like" throughout this file denotes a **project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow**. Subsequent occurrences of "IEEE 1838-like" in this file reference this qualifier. TSV-BIST BIRA computes a repair signature; BISR application assumes a fuse/NVM repair-delivery mechanism that is NOT yet instantiated on this predictive ASAP7 stack — repair signature generation is modeled, silicon repair delivery is a downstream OI.

## 1. Vertical chain order (SYS-060)

```text
package_tap → logic_die_wrapper → base_interface_die_wrapper →
data_die0 → data_die1 → data_die2 → data_die3 → TDO
```

Each die wrapper provides: bypass, die ID, wrapper boundary cells, SCM register, FPP participation control. Any missing die reachable via bypass.

## 2. IEEE 1838-like elements

| Element | Status |
|---|---|
| Die wrapper register (DWR) | architecture-like |
| Bypass | architecture-like |
| Serial control mechanism (SCM) | architecture-like |
| 16-bit project flexible parallel port (FPP) | architecture-like |
| Pre-stack known-good-die model | architecture-like |
| Partial-stack access | architecture-like |
| Full-stack pre-package | architecture-like |
| Post-package | architecture-like |
| Board-level | architecture-like |

NO compliance claim without full DWR/SCM/FPP descriptions + stack-test evidence (SYS-060).

## 3. TSV test patterns (SYS-059)

| Target | Pattern |
|---|---|
| 8 × 128-bit slices | walking lane/pattern |
| Stuck/open/short | abstraction pattern |
| Base-die internal loopback | internal loopback |
| Base-die external loopback | external loopback |
| Slice swap/repair | repair/degrade pattern |

Evidence: 8-slice × 128-bit coverage; fault injection matrix; repair/degrade status.

## 4. HIPI 2.5D link test

- Protocol loopback / remote loopback
- PRBS10
- Lane repair
- Training/data check
- CRC9/ARQ injection

Evidence: per-lane error counters; training state; retry/retrain evidence.

## 5. Test points (SYS-014)

- pre_stack
- partial_stack
- full_stack_pre_package
- post_package
- board_level

Each test point records: topology ID, die-presence bitmap, wrapper instruction, pattern set, result digest, failed interconnect.

JTAG boundary scan covers package external digital connectivity; IEEE 1838-like wrapper covers die/TSV boundary. They do NOT substitute for each other.

## 6. Claim boundary

Architecture-like. No IEEE 1838 compliance claim until full collateral exists (project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive PDK flow). Pre-stack known-good-die is a model only (no real silicon KGD evidence).
