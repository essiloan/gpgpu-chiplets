#!/usr/bin/env bash
# bb-hook-commit-quality-gate.sh — PreToolUse on Bash.
# Runs FIRST (before validate-bash-cmd). Blocks `git commit` on feature/*|dev/* unless
# every touched design/stage has a quality_gate_*.json with pass==true (M-13: per-design scoping).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
cmd="$(printf '%s' "$input" | ti_field command)"

# Only act on git commit
printf '%s' "$cmd" | grep -q 'git commit' || exit 0

# Branch filter: feature/* or dev/* only
branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
case "$branch" in
  feature/*|dev/*) ;;
  *) exit 0 ;;
esac

# CWD fail-closed
git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "❌ not in a git worktree — refusing to commit blind" >&2; exit 2; }

CHANGED="$(git diff --cached --name-only 2>/dev/null || true)"
[ -n "$CHANGED" ] || exit 0

classify() {
  while IFS= read -r f; do
    case "$f" in
      designs/*/rtl/*|designs/*/rtl_artifact.json)                       needs_rtl=1 ;;
      designs/*/verif/*|designs/*/sim_results/*|designs/*/tb/*|designs/*/test_report.json) needs_test=1 ;;
      designs/*/synth*/*|designs/*/cdc/*|designs/*/constraints/*|designs/*/lec/*|designs/*/synth_report.json) needs_synth=1 ;;
      designs/*/pd/*|designs/*/gdsii/*|designs/*/pd_report.json)          needs_pd=1 ;;
    esac
  done
}
needs_rtl=0; needs_test=0; needs_synth=0; needs_pd=0
classify < <(printf '%s\n' "$CHANGED")

# Designs actually touched by this commit (M-13: scope gate to them)
designs_changed="$(printf '%s\n' "$CHANGED" | sed -nE 's|^designs/([^/]+)/.*|\1|p' | sort -u)"

fail_msg=""
check_stage() {  # <design> <stage-dir> <stage-name>
  local d="$1" stage_dir="$2" stage_name="$3" found_pass=0 g
  for g in "designs/$d/$stage_dir"/quality_gate_*.json; do
    [ -f "$g" ] || continue
    if D="$g" "$(cad_python)" -c 'import json,sys,os; sys.exit(0 if json.load(open(os.environ["D"])).get("pass") else 1)' 2>/dev/null; then
      found_pass=1; break
    fi
  done
  [ "$found_pass" = 1 ] || fail_msg="${fail_msg}  designs/$d :: $stage_name gate not passed (no pass=true quality_gate_*.json in $stage_dir/)\n"
}

while IFS= read -r n; do
  [ -n "$n" ] || continue
  [ "$needs_rtl"   = 1 ] && check_stage "$n" "rtl"      "rtl"
  [ "$needs_test"  = 1 ] && check_stage "$n" "verif"    "test"
  [ "$needs_synth" = 1 ] && check_stage "$n" "synth"    "synth"
  [ "$needs_pd"    = 1 ] && check_stage "$n" "pd"       "pd"
done < <(printf '%s\n' "$designs_changed")

if [ -n "$fail_msg" ]; then
  echo "❌ COMMIT BLOCKED — quality gate(s) not satisfied:" >&2
  printf '%b' "$fail_msg" >&2
  echo "    Run the missing bb-gate <domain>, or bypass with: git commit --no-verify" >&2
  exit 2
fi
exit 0
