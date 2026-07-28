---
title: "Retrieval Log: HIPI PDF and Wiki Gap Audit 2026-07-14"
type: reading-log
status: reviewed
source_link: "wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
date_read: 2026-07-14
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/hipi"
  - "concept/retrieval-log"
  - "concept/source-provenance"
confidence: high
---

# Retrieval Log: HIPI PDF and Wiki Gap Audit 2026-07-14

## Task

Compare the user-provided `HIPI协议与实现.pdf` against `wiki/protocols/chiplet`, determine whether design-critical information is missing, and add evidence-controlled enterprise-grade material without turning courseware examples into GB/T 46280 requirements.

## Input Identity

```yaml
source:
  title: HIPI协议与实现
  path: D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf
  sha256: 521F85C7F0C5EDBAA52A189A532C7B09073804A60F3045F1F7934A3A34CFEC25
  bytes: 5454983
  physical_pages: 100
  claimed_slides: 99
  created: 2026-07-02T11:11:27+08:00
  author_metadata: missing
  version_metadata: missing
  classification: internal-courseware
```

## Retrieval and Inspection Method

- Extracted text page-by-page with `pypdf` and retained physical page markers.
- Rendered all 100 pages with `pypdfium2` into ten contact sheets for visual review.
- Re-rendered key pages 53, 58, 60, 69, 72, 79, 82, 89 and 92-95 at higher resolution.
- Searched existing local and remote HIPI wiki notes by headings and protocol terms.
- Compared local and remote path/hash inventory before editing.
- Checked current GB/T 46280 metadata and related standards plans on the official national standards platform.
- Used Arm AXI and AMD/Intel CDC/reset documentation only for cross-domain and AXI engineering corroboration, not as HIPI protocol authorities.

## Existing Notes Checked

- `wiki/protocols/chiplet/hipi-protocol.md`
- `wiki/protocols/chiplet/hipi-phase-a-profile-and-traffic-class-contract.md`
- `wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md`
- `wiki/protocols/chiplet/hipi-paif-cpif-adapter-boundary-contract.md`
- `wiki/protocols/chiplet/hipi-security-debug-management-channel-contract.md`
- `wiki/protocols/chiplet/non-adopted-d2d-and-coherent-protocol-boundary.md`
- `wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md`
- related interface, CBB, CDC/RDC, verification, synthesis and physical-design notes through repository search.

## Queries

- `site:std.samr.gov.cn GB/T 46280.1-2025 芯粒互联接口`
- `site:std.samr.gov.cn GB/T 46280.2-2025 芯粒互联接口`
- `site:std.samr.gov.cn GB/T 46280.3-2025 芯粒互联接口`
- `site:std.samr.gov.cn GB/T 46280.4-2025 GB/T 46280.5-2025`
- official platform links for `20262807-T-339`, `20260745-T-339`, `20260746-T-339`, `20260747-T-339`
- `site:developer.arm.com/documentation/ihi0022/latest AMBA AXI and ACE Protocol Specification`
- `site:docs.amd.com ASYNC_REG reset synchronizer Vivado official`
- `site:intel.com metastability synchronizer Quartus Prime official`

## Sources Evaluated

| source | type | status | reason |
|---|---|---|---|
| GB/T 46280.1-.5-2025 official metadata pages | primary standards authority | used | Confirm current status, dates, TC599 and standard-family boundaries. |
| Authorized GB/T 46280 full text | primary standard | not available in this task | Required for final clause/table compliance verification. |
| User-provided HIPI courseware PDF | internal courseware | used with restrictions | Detailed Controller, LPHY, top and Debug implementation content; no author/version/bibliography. |
| Local `hipi-protocol.md` | internal derived note | used | Broad P1-P5/L1/L2 summary and existing project boundaries. |
| Project `idea/gpgpu-chiplets.md` | internal architecture authority | used | HIPI-only Phase A, internal AXI, no fallback and frozen core boundaries. |
| Arm IHI 0022H | primary vendor specification | used as corroboration | AXI channel handshake/ordering boundary only. |
| AMD UG906/UG912 and Intel metastability docs | official vendor implementation docs | used as corroboration | Reset synchronizer and CDC evidence discipline. |
| Search snippets, generic blogs and unsourced HIPI summaries | low-confidence | rejected | Not needed for design-critical claims. |

## Gap Determination

The gap is real. The main HIPI note already contained most protocol fields, but the knowledge base lacked:

1. PDF identity, hash, physical-page map and exact claim provenance.
2. Controller atomicity, ordering, queueing, Credit epoch and malformed-input behavior.
3. PAIF/CPIF width/type distinction and ready-polarity isolation.
4. Logic PHY invertible mapping, atomic profile commit and calibration ownership.
5. Complete reset/power/clock/training readiness sequence.
6. Debug CDC, trigger/capture, ring-buffer, DMA, security and trace schema.
7. Explicit handling of courseware contradictions and non-normative numbers.
8. Current standards watchlist for 3D PHY and chiplet test projects.

## Important Conflicts Found

- PDF p.20 says 16B is Flit Payload and complete Flit is 18B; p.53 calls 6 x 128-bit slices six Flits.
- PDF p.56 calls protocol Credit custom, while other pages phrase dual Credit as HIPI behavior.
- PDF p.72/p.75/p.82 place CRC/ECC in Logic PHY Data Check, conflicting with Link Layer ownership.
- PAM3/PAM4 and UCIe compatibility are examples/outlook, not current Phase A capabilities.
- Digital capture cannot independently prove an analog eye diagram.
- The p.98-p.99 slow-corner hold/LVT timing story lacks a technically complete causal chain and cannot be reused as a closure recipe.
- UVM and numerical coverage targets in the PDF do not replace the project's Verilator+C++ path or actual reports.

## Notes Created

- `wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md`
- `wiki/protocols/chiplet/hipi-controller-packet-flit-credit-implementation-contract.md`
- `wiki/protocols/chiplet/hipi-logic-phy-datapath-training-and-calibration-contract.md`
- `wiki/protocols/chiplet/hipi-top-integration-clock-reset-power-dft-contract.md`

## Notes Updated

- `wiki/protocols/chiplet/hipi-protocol.md`
- `wiki/protocols/chiplet/hipi-phase-a-profile-and-traffic-class-contract.md`
- `wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md`
- `wiki/protocols/chiplet/hipi-paif-cpif-adapter-boundary-contract.md`
- `wiki/protocols/chiplet/hipi-security-debug-management-channel-contract.md`
- `wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md`
- source registry and generated knowledge catalog after validation.

## Caveats

- The original PDF was not copied into the server repository because its redistribution authority is unknown; only source identity and derived notes are registered.
- Full GB/T 46280 clause/table text was not available in this task. Exact PAIF polarity, Credit fields, 768-bit profile and conformance language remain open until authorized standard review.
- No HIPI RTL, protocol checker, CDC/RDC, formal, synthesis, STA, SI/PI, package or interoperability run was executed as part of this documentation audit.
- No compliance, certification, physical closure or silicon claim is made.

## Next Evidence Needed

- Authorized P2/P3/P4/P5 clause audit with page/table references.
- Frozen Phase A 2D/2.5D, Lane/macro, sideband, PAIF/CPIF and training profile in MAS.
- Executable Packet/Flit and LPHY training reference models.
- Verilator+C++ negative/fault regression plus SVA/formal accounting checks.
- CDC/RDC, synthesis/STA and EPHY/SI/PI evidence for implementation claims.
