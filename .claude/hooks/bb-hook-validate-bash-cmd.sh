#!/usr/bin/env bash
# bb-hook-validate-bash-cmd.sh — PreToolUse on Bash.
# Two-tier pattern enforcement (BLOCK exit 2 / WARN exit 0) + recoverability ban + secret stripping.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
cmd="$(printf '%s' "$input" | ti_field command)"

[ -n "$cmd" ] || exit 0

# ── BLOCK tier (exit 2) ─────────────────────────────────────────────────
BLOCK_PATTERNS=(
  'curl[^|]*[[:space:]]*\|[[:space:]]*(ba)?sh'
  'wget[^|]*[[:space:]]*\|[[:space:]]*(ba)?sh'
  'bash[[:space:]]+-i[^>]*>[[:space:]]*/dev/tcp/'
  'nc[[:space:]]+-[a-z]*l'
  'mkfs\.[a-z0-9]+[[:space:]]+/dev/'
  'dd[[:space:]]+if=[^[:space:]]+[[:space:]]+of=/dev/[a-z]+'
  '>[[:space:]]*/etc/passwd'
  '>[[:space:]]*/etc/shadow'
  'chmod[[:space:]]+[0-7]*777[[:space:]]+/'
)
for pat in "${BLOCK_PATTERNS[@]}"; do
  if printf '%s' "$cmd" | grep -Eq "$pat"; then
    echo "❌ BLOCKED: command matched dangerous pattern: $pat" >&2
    exit 2
  fi
done

# ── Recoverability ban (project rule: never rm/git-reset; mv to temp/deleted/ instead) ──
RECOVER_BAN=(
  '(^|[[:space:];&|])(/bin/)?rm([[:space:]]|-)'
  '(^|[[:space:];&|])git[[:space:]]+reset[[:space:]]'
  'git[[:space:]]+checkout[[:space:]].*[[:space:]]--[[:space:]]'
  'git[[:space:]]+checkout[[:space:]]+--[[:space:]]'
)
for pat in "${RECOVER_BAN[@]}"; do
  if printf '%s' "$cmd" | grep -Eq "$pat"; then
    echo "❌ BLOCKED (recoverability ban): matched '$pat'." >&2
    echo "    Cadence EDA artifacts are expensive to regenerate. Use 'mv <files> temp/deleted/' instead of rm." >&2
    exit 2
  fi
done

# ── WARN tier (exit 0) ──────────────────────────────────────────────────
# SC2088: the '~' entries below are literal regex patterns matched against $cmd
# by grep, not paths to be tilde-expanded. Keep them literal (whole-array scope).
# shellcheck disable=SC2088
WARN_PATTERNS=(
  'rm[[:space:]]+-rf[[:space:]]+(/|~)'
  '[[:space:]]sudo[[:space:]]'
  'chmod[[:space:]]+[0-7]*777'
  '>[[:space:]]*/etc/'
  '~/.ssh/'
  '~/.aws/'
  '>[[:space:]]*~/\.claude/settings'
  'eval.*\$\('
)
for pat in "${WARN_PATTERNS[@]}"; do
  if printf '%s' "$cmd" | grep -Eq "$pat"; then
    echo "⚠️  WARN: command matched caution pattern: $pat" >&2
    break
  fi
done

# ── Secret stripping for any echoed preview ─────────────────────────────
# SC2034: `preview` is deliberately computed here (secret-redacted view of $cmd)
# for downstream hooks that source this env; nothing is echoed on a clean pass.
# shellcheck disable=SC2034
preview="$(printf '%s' "$cmd" | head -c 300 \
  | sed -E 's/(Authorization:[[:space:]]*Bearer[[:space:]]+)[^[:space:]]+/\1***/g' \
  | sed -E 's/(token=)[^[:space:]]+/\1***/g' \
  | sed -E 's/(password=)[^[:space:]]+/\1***/g' \
  | sed -E 's/(api[_-]?key=)[^[:space:]]+/\1***/g' \
  | sed -E 's/(secret=)[^[:space:]]+/\1***/g' \
  | sed -E 's/sk-[A-Za-z0-9]{20,}/***/g')"
# (preview only used if a downstream hook echoes it; nothing echoed here on clean pass)
exit 0
