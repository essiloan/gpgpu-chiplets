# cadence_harness Claude Code Harness Architecture

Status: reviewed  
Last updated: 2026-07-08

## Scope

This note defines the project-local Claude Code harness boundary for `cadence_harness`.
It is intentionally narrower than ECC: this repository is not a general multi-harness plugin
catalog; it is a Cadence digital-IC flow harness for ASAP7 / Chiplet_Server.

## Evidence Checked

### Official Claude Code References

| Source | Evidence Used | Consequence |
|--------|---------------|-------------|
| [Claude Code settings](https://docs.anthropic.com/en/docs/claude-code/settings) | Project settings and permission/hook configuration are represented in `.claude/settings.json`. | Keep Cadence-specific env, hook wiring, and permission denial rules in `.claude/settings.json`. |
| [Claude Code hooks](https://docs.anthropic.com/en/docs/claude-code/hooks) | Hooks are configured through JSON matcher/command entries and receive structured tool-event context. | Hook commands must be explicit, project-root anchored, and fail-closed only for policy violations. |
| [Claude Code slash commands](https://docs.anthropic.com/en/docs/claude-code/slash-commands) | Project slash commands live under `.claude/commands/` as Markdown prompts. | Keep `/bba-*` command trampolines in `.claude/commands`, thin and agent-oriented. |
| [Claude Code subagents](https://docs.anthropic.com/en/docs/claude-code/sub-agents) | Project subagents live under `.claude/agents/` with YAML frontmatter. | Keep the five `bba-*` orchestrators as project-local subagents. |
| [Claude Code skills](https://docs.anthropic.com/en/docs/claude-code/skills) | Skills use `SKILL.md` with optional bundled scripts, references, and assets. | Keep each `bb-*` leaf flow as a self-contained skill directory. |

### Community / Cross-Harness References

| Source | Evidence Used | Consequence |
|--------|---------------|-------------|
| Same-directory ECC project: `../ECC/CLAUDE.md` | ECC separates agents, skills, commands, hooks, scripts, and docs as distinct surfaces. | Preserve the same surface taxonomy, but scoped to Cadence IC design instead of general software work. |
| Same-directory ECC: `../ECC/.claude/ecc-tools.json` and `../ECC/.claude/identity.json` | ECC records installed/managed assets and project identity as JSON metadata. | Add `.claude/cadence-harness.json` and `.claude/identity.json`. |
| Same-directory ECC: `../ECC/docs/architecture/harness-adapter-compliance.md` | ECC treats each harness surface as an adapter with explicit verification commands and limitations. | Record what is native Claude Code vs. what is only a documented upgrade path. |
| [Agent Skills community specification](https://agentskills.io/) | Skills should be portable, focused, and include only needed resources/scripts. | Keep Cadence leaf skills narrow and avoid moving unrelated docs into skill context. |

## Boundary Policy

All non-documentation harness assets must live under `.claude`.

Allowed outside `.claude`:

- `README.md` — human-facing project overview.
- `doc/` — human-facing long-form guides and design-analysis reports.
- `.gitignore` — root-level Git hygiene; it is allowed because Git requires it at the repository root.

Disallowed outside `.claude`:

- Runtime scripts such as `cadence_env.sh`.
- Claude project memory such as `CLAUDE.md`.
- Skill/agent/command configuration.
- Schemas, references used by agents, hook logic, and validation scripts.

The current layout is enforced by:

```bash
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-surface-integrity
```

## Runtime Surface

| Surface | Directory | Rule |
|---------|-----------|------|
| Project memory | `.claude/CLAUDE.md` | Authoritative agent instructions for this harness. |
| Settings / hooks / permissions | `.claude/settings.json` | Uses project-root anchored hook commands and `BB_CAD_ENV=.claude/scripts/cadence_env.sh`. |
| Agents | `.claude/agents/*.md` | Five `bba-*` orchestrators only; no leaf tool logic here. |
| Commands | `.claude/commands/*.md` | Thin slash-command trampolines; should not duplicate full agent policy. |
| Skills | `.claude/skills/*/SKILL.md` | Each leaf tool owns its scripts/references/assets. |
| Shared scripts | `.claude/scripts/*` | Cross-skill utilities: `cadence_env.sh`, layout/surface audit, and optional adaptive state helper. |
| Hook scripts | `.claude/hooks/*` | Policy enforcement only; no EDA flow orchestration. |
| Schemas | `.claude/schemas/*.json` | Inter-stage report contracts. |
| References | `.claude/references/*.md` | Agent-readable canonical facts, tool versions, conventions, architecture notes, and audit evidence. |
| Run artifacts | `.claude/run_artifacts/**` | Generated smoke logs and session summaries only; not a source/config surface. |

## Local Knowledge Surface

`cadence_harness` now has a deterministic local learning surface outside the runtime/config boundary:

- `wiki/**` stores reusable engineering knowledge, protocol/CBB notes, verification/synthesis/PD patterns, PDK/tool digests, glossary terms, and curated local source digests.
- `.claude/references/knowledge_source_policy.md`, `.claude/references/knowledge_taxonomy.md`, `.claude/references/source_registry.yaml`, and `.claude/references/synonyms.yaml` govern source quality and keyword expansion.
- `.claude/scripts/knowledge/*.py` maintain the local directory architecture, normalize/validate wiki front matter, validate the source registry, extract local PDF text into rebuildable caches, build the generated catalog, and search local knowledge.
- `.claude/skills/bb-search-knowledge/` provides the unified local-only search entry point.
- `.claude/run_artifacts/knowledge_index/` and `.claude/run_artifacts/knowledge_cache/` are generated and rebuildable; they are not source/config surfaces.

No WebSearch, MCP, network crawler, embedding service, or external retrieval path is introduced by this local learning layer.

## Cadence-Specific Consequences

- `BB_CAD_ENV` defaults to `.claude/scripts/cadence_env.sh`.
- Python runners resolve relative `BB_CAD_ENV` values against the harness root before sourcing.
- No hardcoded license endpoint is stored in the repository.
- Chiplet_Server reality stays canonical for runnable engines:
  Genus, Xcelium, Innovus, Conformal `lec`, JasperGold/JG.
- Standalone Tempus, Voltus, Quantus, Pegasus, and IMC remain documented upgrade paths until a
  live server probe proves installation and command signatures.


## Server Deployment Boundary

The authoritative deployment reviewed in this pass is `/home/s8/Babel` on
`Chiplet_Server`. The associated PDK root is `/home/s8/PDK/asap7`. Server-specific PDK paths are
encoded as environment defaults in `.claude/settings.json` and `.claude/scripts/cadence_env.sh`,
while user overrides remain possible through shell environment variables. The layout and PDK
binding are checked with:

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-surface-integrity --check-pdk
```

The 2026-07-08 PDK extraction pass produced r28 standard-cell Liberty `.lib` files in place. Synthesis/timing skills now use the default `BB_GENUS_LIB_GLOB` unless a caller provides an override.

## Gaps / Non-Goals

- This is not an ECC-style universal plugin pack.
- This does not install into `~/.claude`; it is project-local.
- Hooks do not replace full signoff verification; Cadence signoff state still comes from reports
  produced by the relevant `bb-invoke-*` skills.


## Surface Integrity Policy

The 2026-07-08 audit tightened `.claude/scripts/audit_harness_layout.py` so it validates more than top-level layout. With `--check-surface-integrity`, the audit checks:

- `agents/*.md` frontmatter name matches filename.
- `commands/*.md` point to an existing `bba-*` agent or `bb-*` skill.
- `settings.json` hook commands point to existing hook files.
- `skills/*/SKILL.md` resource references resolve either skill-local resources, cross-skill `.claude/skills/...` paths, or harness-level `.claude/schemas/...` / `.claude/references/...` paths.
- Python files with shebangs use `/home/s8/Babel/.venv/bin/python`.

`run_artifacts/` is intentionally excluded from source-resource closure. Python bytecode caches are inventoried but new bytecode generation is disabled by `PYTHONDONTWRITEBYTECODE=1`.


## Project-Side Data Plane

The active Babel project now has a strict Cadence full-flow directory contract outside `.claude`:

- `platforms/asap7/` records the server-local ASAP7 binding (`platform_manifest.json`, `mmmc/corners.yaml`, `mmmc/views.tcl`) without copying PDK collateral.
- `designs/<design>/` is the stable design data plane: idea, PRD, architecture, MAS, RTL, constraints, verification, synthesis, LEC, physical design, STA, power, physical verification, GDSII, reports, handoffs, stale markers, and run archives.
- `designs/<design>/runs/<run_tag>/` preserves exact EDA run evidence in `manifest.json`, `scripts/`, `log/`, `report/`, `data/`, and `work/`.

The directory contract is maintained by:

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --apply
```

The full audit includes this project-side data plane with `--check-project-layout`.
