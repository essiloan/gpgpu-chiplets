---
title: ASAP7 Licensing Redistribution and Provenance Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 source provenance and redistribution policy
source_links:
  - "local:/home/s8/PDK/asap7/README.md"
  - "local:/home/s8/PDK/asap7/asap7sc7p5t_28/license/LICENSE.txt"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/Calibre_Usage_Instructions.txt"
  - "https://github.com/The-OpenROAD-Project/asap7"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [source-control, documentation, publication]
topic_tags: [pdk/asap7, concept/licensing, concept/provenance, area/eda-tools]
confidence: high
---

# ASAP7 Licensing Redistribution and Provenance Contract

## License Facts

The local ASAP7 README states that ASAP7 PDK and libraries use the BSD 3-Clause license. The r28 library contains a local license file under `asap7sc7p5t_28/license/LICENSE.txt`. Use the local license file and public repository as the authority for redistribution terms.

## Redistribution Rules for This Wiki

- Link to PDK files; do not copy large PDK collateral into wiki notes.
- Do not paste DRM rule tables, full Liberty content, GDS content, or proprietary deck material.
- Keep short excerpts purposeful and within copyright-safe limits.
- Treat Calibre decks as separately downloaded collateral with their own site policy; do not assume they are redistributable.
- Record local path, commit, version, and access date when a note depends on PDK content.

## Provenance Fields

Every ASAP7 run or design note should record:

| Field | Example |
|---|---|
| PDK root | `/home/s8/PDK/asap7` |
| Git remote | `https://github.com/The-OpenROAD-Project/asap7.git` |
| Git commit | `d24f8b8` |
| PDK release | `1.7` |
| Cell library | `asap7sc7p5t_28` |
| DRM | `asap7_drm_201207a.pdf` |
| Source date | `2026-07-09` for this expansion |

## Citation Policy

For publication-like artifacts, include:

- ASAP7 PDK paper citation from the repository README;
- ASAP7 7.5-track cell-library paper citation when cell-library PPA is discussed;
- local PDK commit and harness run manifest;
- tool versions and command evidence.

## Sensitive Information

Do not capture:

- license server endpoints;
- environment variables containing tokens or secrets;
- private PDK mirror credentials;
- foundry or vendor deck content outside permitted disclosure;
- full proprietary runsets if later added.

## Review Checklist

```text
[ ] PDK source path and commit recorded.
[ ] License source linked.
[ ] No large copied PDK tables or files.
[ ] Calibre/deck redistribution caveat present.
[ ] Public citations included where appropriate.
```

