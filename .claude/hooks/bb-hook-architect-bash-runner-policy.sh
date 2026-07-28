#!/usr/bin/env bash
# bb-hook-architect-bash-runner-policy.sh — PreToolUse on Bash.
# The bba-architect coordinator + workers have NO general shell: Bash may drive ONLY the approved
# architecture control-plane scripts (plan §5.1 CONTROL_PLANE_BASH / §11.1
# architect-bash-runner-policy / §26.4 command family) — never a raw file mutation, never a
# design-spec editor, never an arbitrary command.
#
# This hook is INTENTIONALLY NARROW and correctness-scoped: it only bites a command that TOUCHES
# the architecture spine (mentions an architecture_*.py control script, one of the arch release
# scripts, or an architecture path) AND is not one of the approved invocations. A command that
# has nothing to do with architecture (git, ls, grep, source env, other-domain rtl_*/synth_*/pd_*
# scripts, bb-* skills) passes untouched — PreToolUse cannot see which agent is calling, so a
# blanket allowlist would wrongly block the main session and sibling domains.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Bash" ] || exit 0

command="$(printf '%s' "$input" | ti_field command)"
[ -n "$command" ] || exit 0

# The approved architecture control-plane scripts (plan §16.4 / §26.4). A Bash command that
# invokes one of these (via $BB_CAD_PYTHON) is the sanctioned control plane → always allow.
_approved='architecture_preflight\.py|architecture_state\.py|architecture_event_journal\.py|architecture_workgraph\.py|architecture_authority\.py|architecture_candidate\.py|architecture_contract_ir\.py|architecture_graph_check\.py|architecture_counter_check\.py|architecture_transaction_models\.py|architecture_static_gate\.py|architecture_mutation_runner\.py|architecture_review_manifest\.py|validate_architecture_fanin\.py|assemble_architecture_release\.py|promote_architecture_candidate\.py'
if printf '%s' "$command" | grep -qE "($_approved)"; then
  exit 0
fi

# Not an approved architecture script. Only intervene if the command is nonetheless reaching
# INTO the architecture spine by hand (writing/moving/redirecting into a design's architecture/
# tree, or hand-editing a canonical compat spec). Everything else is out of this hook's scope.
#   - redirection into an architecture/ path            (>  designs/*/architecture/…)
#   - a mutating coreutil targeting architecture/…       (cp/mv/tee/sed -i/dd/truncate)
# NOTE: the write-redirect match uses '[^&]>' to avoid false-positives on fd-merge '2>&1'.
if printf '%s' "$command" | grep -qE '([^&]>>?[[:space:]]|^>>?[[:space:]]|tee|cp|mv|dd|truncate|sed +-i)' \
   && printf '%s' "$command" | grep -qE 'designs/[^[:space:]]+/(architecture|arch_spec|mas)/'; then
  cat >&2 <<EOF
❌ BASH BLOCKED — architecture spine may only be driven through approved control scripts
    command: $command

    The bba-architect coordinator/workers must not hand-mutate the architecture spine or a
    canonical compat spec from the shell. Use the approved control-plane scripts (via
    \$BB_CAD_PYTHON):
      architecture_{preflight,state,event_journal,workgraph,authority,candidate,contract_ir}.py
      architecture_{graph_check,counter_check,transaction_models,static_gate,mutation_runner}.py
      architecture_review_manifest.py / validate_architecture_fanin.py
      assemble_architecture_release.py / promote_architecture_candidate.py
    (bba-architect refactor plan §5.1 CONTROL_PLANE_BASH / §11.1 / §26.4.)
EOF
  exit 2
fi
exit 0
