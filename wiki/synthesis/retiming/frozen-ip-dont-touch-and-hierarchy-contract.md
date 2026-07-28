---
title: Frozen IP Dont Touch and Hierarchy Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness frozen IP synthesis hierarchy policy
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "local:/home/s8/Babel/wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, synthesis]
topic_tags: [area/chiplet, area/rtl, concept/synthesis, concept/frozen-ip]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Frozen IP Dont Touch and Hierarchy Contract

## Decision

Synthesis must preserve the architecture boundary around frozen GPGPU and DRAM VIP IP. Hierarchy controls are part of the design contract, not cosmetic tool directives.

## Boundary Classes

| boundary | policy |
|---|---|
| raw `GPU` top and internals | no source edits; no architecture-changing retime/flatten assumptions. |
| `gpgpu_subsystem_wrapper` | optimization allowed, but public interface stable. |
| TL-like-to-AXI adapter | optimization allowed inside its contract. |
| `DRAM_AXI_VIP` core | no parameter or semantic changes. |
| DRAM wrapper/bank decoder | optimization allowed with address/banking evidence. |
| security/lifecycle/RAS registers | preserve visibility and reset behavior. |

## Dont-Touch Is Not a Shortcut

`dont_touch` or hierarchy preservation can protect correctness, but overuse can block timing closure. Use it for:

- frozen IP boundaries;
- software-visible registers;
- debug/trace anchors;
- CDC synchronizer structures;
- blackbox or model boundaries;
- security/lifecycle state machines.

Avoid using it to hide unsynthesizable or poorly structured wrapper logic.

## Hierarchy Record

```yaml
hierarchy_policy:
  preserve:
    - path: u_gpgpu_core
      reason: frozen reused RTL IP
    - path: u_dram_vip_bank*
      reason: Phase A VIP semantic boundary
  optimize:
    - path: u_tl_axi_adapter
      allowed_transforms: [mapping, sizing, local_buffering]
  flatten:
    - path: small_comb_glue
      condition: no debug or interface effect
```

## Review Hooks

- LEC setup must know which blackboxes or preserved boundaries are expected.
- CDC/RDC tools must recognize synchronizer structures after synthesis.
- Debug scripts must not depend on optimized-away internal names unless explicitly exempt.
- Area/timing reports should be summarized by stable hierarchy groups.

## GPGPU-Chiplet Rule

If timing fails through frozen raw GPGPU internals, the fix is architecture escalation or wrapper-boundary pipelining. It is not a license to rewrite the GPGPU microarchitecture.

