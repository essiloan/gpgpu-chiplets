#!/usr/bin/env bash
# bb-hook-validate-input-schema.sh — UserPromptSubmit.
# Validates the upstream artifact of a bba-guru-* agent against its schema before the
# agent starts. Fail-CLOSED. Writes a <upstream>-needs-fix handoff on failure.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
. "$SCRIPT_DIR/lib/common.sh"

PROJECT_ROOT="$(project_root 2>/dev/null || true)"
if [ -z "$PROJECT_ROOT" ] && [ -d "$SCRIPT_DIR/../.." ]; then
  PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
fi
if [ -z "$PROJECT_ROOT" ] || [ ! -d "$PROJECT_ROOT" ]; then
  echo "❌ AGENT_START_BLOCKED: cannot resolve CLAUDE project root for bb-hook-validate-input-schema" >&2
  exit 2
fi
cd "$PROJECT_ROOT" || {
  echo "❌ AGENT_START_BLOCKED: cannot cd to project root $PROJECT_ROOT" >&2
  exit 2
}

AGENT=""; DESIGN=""
if [ -t 0 ]; then
  # Manual mode: ./bb-hook-validate-input-schema.sh <agent> <design>
  AGENT="${1:-}"; DESIGN="${2:-}"
else
  prompt="$(read_stdin_json | "$(cad_python)" -c 'import sys,json; print(json.load(sys.stdin).get("prompt",""))' 2>/dev/null || true)"
  AGENT="$(PROMPT="$prompt" "$(cad_python)" -c '
import os, re
prompt = os.environ.get("PROMPT", "")
match = re.search(r"^[ \t]*/(bba-architect|bba-guru-[a-z-]+)\b", prompt)
print(match.group(1) if match else "")
')"
  [ -n "$AGENT" ] || exit 0
  DESIGN="$(PROMPT="$prompt" "$(cad_python)" -c '
import os, re, sys
prompt = os.environ.get("PROMPT", "")
cmd = re.search(r"^[ \t]*/(?:bba-architect|bba-guru-[a-z-]+)\b[^\S\r\n]*([^\s]+)?", prompt)
arg = (cmd.group(1) or "") if cmd else ""
if arg:
    path_arg = re.match(r"(?:\./)?designs/([A-Za-z0-9_-]+)(?:/|$)", arg)
    if path_arg:
        print(path_arg.group(1))
        sys.exit(0)
    if re.match(r"^[A-Za-z0-9_-]+$", arg):
        print(arg)
        sys.exit(0)
slugs = sorted(set(re.findall(r"(?:^|[^A-Za-z0-9_.-])designs/([A-Za-z0-9_-]+)(?=/|$)", prompt)))
if len(slugs) == 1:
    print(slugs[0])
elif len(slugs) > 1:
    print("\n".join(slugs))
')"
fi

[ -n "$AGENT" ] || exit 0
[ -n "$DESIGN" ] || exit 0
if [[ "$DESIGN" == *$'\n'* ]]; then
  echo "❌ AGENT_START_BLOCKED: ambiguous design slug(s): $(printf '%s' "$DESIGN" | tr '\n' ' ')" >&2
  exit 2
fi

# Validate design slug BEFORE interpolating it into any path (path-traversal guard;
# matches the canonical ^[a-z0-9][a-z0-9_-]{0,31}$ used by schemas + peer hooks
# write-arch-freeze-check / change-propagate).
[ -n "$DESIGN" ] || exit 0
if [[ ! "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]]; then
  echo "❌ AGENT_START_BLOCKED: invalid design slug '$DESIGN' (expected ^[a-z0-9][a-z0-9_-]{0,31}\$)" >&2
  exit 2
fi

case "$AGENT" in
  bba-guru-rtl)          A="designs/$DESIGN/mas/mas.json";        S="mas.schema.json";           U="arch" ;;
  bba-guru-verification) A="designs/$DESIGN/rtl_artifact.json";   S="rtl_artifact.schema.json";  U="rtl"  ;;
  bba-guru-synthesis)    A="designs/$DESIGN/test_report.json";    S="test_report.schema.json";   U="verif"  ;;
  bba-guru-pd)           A="designs/$DESIGN/synth_report.json";   S="synth_report.schema.json";  U="synth" ;;
  bba-architect)
    # Architect consumes free-form idea/*.md (no schema). parsed_idea.json is its OWN
    # output, so validate it only when already present (re-run hygiene); first run just
    # needs idea/ to contain >=1 markdown idea. Fail-closed if idea/ is empty.
    IDEA_DIR="designs/$DESIGN/idea"
    if [ ! -d "$IDEA_DIR" ] || [ -z "$(find "$IDEA_DIR" -name '*.md' -type f 2>/dev/null | head -1)" ]; then
      mkdir -p "designs/$DESIGN/.handoff"
      { echo "# idea-needs-fix"; echo "- timestamp: $(iso_now)"; echo "- artifact: $IDEA_DIR";
        echo "- reason: idea/ has no *.md idea input"; echo "- triggered_by: bb-hook-validate-input-schema (agent=$AGENT)"; } > "designs/$DESIGN/.handoff/idea-needs-fix.md"
      echo "❌ AGENT_START_BLOCKED: $IDEA_DIR has no *.md idea input for $AGENT" >&2; exit 2
    fi
    PARSED="$IDEA_DIR/parsed_idea.json"
    [ -f "$PARSED" ] || exit 0
    A="$PARSED"; S="idea.schema.json"; U="idea"
    ;;
  *) exit 0 ;;   # no recognized agent — nothing to gate
esac

SCHEMA=".claude/schemas/$S"

# Fail-closed if jsonschema missing (D8-06/X-11)
"$(cad_python)" -c 'import jsonschema' 2>/dev/null || {
  echo "❌ AGENT_START_BLOCKED: jsonschema python package missing. Install inside /home/s8/Babel .venv: uv add --dev jsonschema" >&2
  exit 2
}

# Missing artifact
if [ ! -f "$A" ]; then
  mkdir -p "designs/$DESIGN/.handoff"
  {
    echo "# ${U}-needs-fix"
    echo "- timestamp: $(iso_now)"
    echo "- artifact: $A (MISSING)"
    echo "- schema: $SCHEMA"
    echo "- reason: upstream artifact not present"
    echo "- triggered_by: bb-hook-validate-input-schema (agent=$AGENT)"
  } > "designs/$DESIGN/.handoff/${U}-needs-fix.md"
  echo "❌ AGENT_START_BLOCKED: missing upstream artifact $A for $AGENT" >&2
  exit 2
fi

# Size cap (D8-14): > 10 MB → block
sz=$(stat -c%s "$A" 2>/dev/null || stat -f%z "$A" 2>/dev/null || echo 0)
if [ "$sz" -gt 10485760 ]; then
  echo "❌ AGENT_START_BLOCKED: artifact $A exceeds 10 MB" >&2; exit 2
fi

# Validate
schema_err="$(ARTIFACT="$A" SCHEMA="$SCHEMA" "$(cad_python)" -c '
import json, os, sys
import jsonschema
a = json.load(open(os.environ["ARTIFACT"]))
s = json.load(open(os.environ["SCHEMA"]))
try:
    jsonschema.validate(a, s)
except jsonschema.ValidationError as e:
    print(f"SCHEMA_FAIL: {e.message} @ {list(e.absolute_path)}", file=sys.stderr)
    sys.exit(1)
' 2>&1 >/dev/null)" || {
  reason="$(printf '%s' "$schema_err" | head -1)"
  mkdir -p "designs/$DESIGN/.handoff"
  {
    echo "# ${U}-needs-fix"
    echo "- timestamp: $(iso_now)"
    echo "- artifact: $A"
    echo "- schema: $SCHEMA"
    echo "- reason: schema validation failed — $reason"
    echo "- triggered_by: bb-hook-validate-input-schema (agent=$AGENT)"
  } > "designs/$DESIGN/.handoff/${U}-needs-fix.md"
  echo "❌ AGENT_START_BLOCKED: $A failed schema $S" >&2
  exit 2
}
exit 0
