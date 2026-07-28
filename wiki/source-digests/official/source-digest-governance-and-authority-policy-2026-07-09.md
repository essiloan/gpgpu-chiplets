---
title: Source Digest Governance and Authority Policy 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness source-digests governance
source_links:
  - "local:/home/s8/Babel/.claude/references/knowledge_source_policy.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_taxonomy.md"
  - "local:/home/s8/Babel/.claude/references/source_registry.yaml"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "https://www.iso.org/standard/74393.html"
  - "https://csrc.nist.gov/publications/detail/sp/800-160/vol-1-rev-1/final"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/digital-ic-design, concept/provenance, concept/source-quality]
confidence: high
---

# Source Digest Governance and Authority Policy

## Purpose

`wiki/source-digests` is the project-level routing layer for evidence. It records which external and local source families are appropriate for architecture, RTL, verification, synthesis, physical design, and signoff discussions. It is not a replacement for the original standards, vendor manuals, local RTL, local tool reports, or local PDK files.

## Authority Order

| Order | Source class | Examples | Allowed use | Boundary |
|---|---|---|---|---|
| A0 | Local project authority | `idea/gpgpu-chiplets.md`, local RTL, local harness references, run reports | Project constraints, allowed edit boundary, current tool behavior, local PDK availability | Overrides external examples when the issue is project-specific. |
| A1 | Official standards and agency guidance | ISO/IEC/IEEE 42010, NIST SP 800-160, NIST SP 800-193, Accellera, Arm AMBA, IEEE 1838 | Vocabulary, architecture governance, interface concepts, requirement and assurance discipline | Does not imply full compliance unless implementation evidence exists. |
| A2 | Company official documentation | Cadence, TSMC, AMD, NVIDIA official public pages | Tool/product capability framing, 3D-IC/accelerator ecosystem context, terminology | Local installed versions and run logs remain canonical for executable behavior. |
| A3 | High-quality open-source project docs | OpenROAD, Verilator, OpenTitan, lowRISC, Linux kernel, PULP, Chipyard | Practical patterns, review checklists, debug leads, reusable style | Adapt patterns only; do not import incompatible architecture decisions. |
| A4 | Papers and benchmarks | Roofline, MLPerf, TinyStories, heterogeneous integration papers/roadmaps | Performance modeling, workload context, architecture tradeoff framing | Not evidence of Babel RTL timing, area, power, or signoff closure. |
| A5 | Forums, blogs, issue threads | Community debugging hints | Leads for further checking | Never sole evidence for signoff, standards, or license-sensitive tool behavior. |

## Non-Drift Rules

- Existing source maps remain routing notes; do not rewrite them into design decisions.
- External sources may improve vocabulary and review depth, but they do not relax local prohibitions: HIPI-only external D2D, frozen GPGPU RTL, Phase A DRAM AXI VIP, non-coherent software-managed memory, wrapper-only integration.
- A digest may cite Cadence/TSMC/AMD/NVIDIA public pages for context, but any local claim about `Chiplet_Server` must cite local references or run reports.
- A digest may cite standards for concepts, but compliance language must be avoided unless a local implementation, checker, or review artifact supports it.
- Community and paper sources must be labeled as background or design rationale, not as normative project requirements.

## Promotion Path

```text
source found
  -> source quality classified
  -> source digest or topic wiki entry created
  -> source_registry record added
  -> front matter normalized and validated
  -> catalog rebuilt
  -> bb-search-knowledge query checked
```

## Required Fields for New Digests

| Field | Requirement |
|---|---|
| `title` | Searchable and date-qualified when the digest is a snapshot. |
| `type` | `source-digest`. |
| `status` | `reviewed` after source links and boundaries are checked. |
| `source_links` | Include local authority links plus external source URLs that were actually consulted. |
| `source_quality` | Use `mixed-primary-and-internal` when the digest combines official sources and project synthesis. |
| `last_verified` | Date on which source availability and local relevance were checked. |
| `topic_tags` | Include `concept/provenance` or `concept/source-quality` for routing. |
| `confidence` | Reflects source quality and applicability, not writing polish. |

## Retrieval and Citation Guidance

Use source digests to answer:

- "Which source should I read first for this topic?"
- "Can this external claim be used as a project rule?"
- "What source class is acceptable for this flow stage?"
- "Where should a new curated note live?"

Do not use source digests to answer:

- exact protocol clause text;
- exact Cadence command behavior on the server;
- exact ASAP7 library/corner facts;
- exact RTL interface widths and instances;
- final signoff readiness.

For those questions, read the original standard/manual/local file/run report and cite the precise source.

## Review Checklist

- The digest distinguishes local facts from source-derived interpretation.
- Each external source has an applicability boundary.
- No private support portal content, license data, or secret path is embedded.
- No external architecture option is promoted over the frozen local project constraints.
- Search keywords cover both formal names and common aliases.
- The source registry has a matching record.

