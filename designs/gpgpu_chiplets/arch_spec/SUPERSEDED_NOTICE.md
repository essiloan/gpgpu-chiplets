# arch_spec/ — SUPERSEDED PROJECTIONS

**Status: NON-AUTHORITATIVE as of ARCH-R-0002 successor round (2026-07-15)**

The files in this directory were created during pre-spine architecture iterations.
They contain stale values including:
- "287 modules" (correct: 18 canonical M01-M18 + 285 frozen GPGPU files)
- Internal PLL references (correct: 4 domains @ 500MHz, PLL behavioral black-box OI-CLK)
- Custom HIPI sequence (correct: standard pointer/window ARQ per SYS-053)
- Legacy DFT values 6/8/16/99%/90% (correct: evidence-sized only per UD-003)
- DRAM frozen read-only (correct: project-owned authorized-write)

## Authoritative Sources (for RTL workers)

| What | Authoritative Path | Format |
|------|-------------------|--------|
| Module contracts (ports, FSM, counters, CDC) | `architecture/contracts/modules/` | JSON (sealed in ARCH-C-0002) |
| System contracts (clock, address, CDC, topology) | `architecture/contracts/system/` | JSON (sealed in ARCH-C-0002) |
| Integration (module tree, connections, authority) | `architecture/contracts/integration/` | JSON (sealed in ARCH-C-0002) |
| MAS (full module allocation) | `mas/mas.json` | JSON (sealed in ARCH-C-0004, sha256=fa77ab3a...) |
| PRD (requirements) | `PRD.md` | Markdown (sealed in ARCH-R-0001) |
| Ownership manifest | `rtl/rtl_ownership_manifest.json` | JSON |

## Do NOT Use These Files For RTL Implementation

RTL workers MUST consume sealed JSON contracts from `architecture/contracts/` and `mas/mas.json`.
These markdown/YAML files are retained for human reference and migration traceability only.
