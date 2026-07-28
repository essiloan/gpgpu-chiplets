# ASAP7 Platform Binding for cadence_harness

Status: active  
Host: Chiplet_Server  
PDK root: `/home/s8/PDK/asap7`

This directory is a lightweight project-side binding for the server-local ASAP7 PDK. It records paths, corner policy, and Cadence flow bindings; it does not duplicate PDK collateral.

Canonical files:

- `platform_manifest.json` — machine-readable PDK/tool binding used by Claude Code agents and audit scripts.
- `mmmc/corners.yaml` — canonical ASAP7 corner names and Liberty/QRC glob policy.
- `mmmc/views.tcl` — template MMMC view setup for Innovus integrated timing.

Do not place Cadence license endpoints, private environment variables, or copied PDK archives in this directory.
