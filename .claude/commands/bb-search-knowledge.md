---
description: Search local-only Babel/Cadence harness knowledge across wiki, references, skill references, and PDF text cache.
argument-hint: <query>
---

Run the `bb-search-knowledge` skill (definition: `.claude/skills/bb-search-knowledge/SKILL.md`) with `$ARGUMENTS` as the user-supplied local query.

Before execution, source `.claude/scripts/cadence_env.sh` and use `$BB_CAD_PYTHON`. This command is local-only: do not use WebSearch, WebFetch, MCP, curl, wget, browser automation, embedding/vector services, or external retrieval. Report the exact local file paths returned by the skill.
