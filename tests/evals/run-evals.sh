#!/usr/bin/env bash
# Gitlore eval runner — memory commit flow.
# Requires: claude and jq in PATH, Claude Code API access (Claude Max or ANTHROPIC_API_KEY).
# Must run in an unsandboxed environment: the API is reachable from inside the
# Claude Code sandbox, but ~/.claude/projects/ (where session transcripts live)
# is read-only there, so turn 1 never persists and turn 2's --resume finds no
# conversation. The pre-flight probe below is a single turn and does NOT catch
# this — it passes sandboxed.
set -e

# The runner drives the `claude` CLI in --print mode: hooks fire and
# additionalContext injects, with no Python/uv dependency.
command -v claude >/dev/null 2>&1 || { echo "error: claude not found (required for the eval runner)" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "error: jq not found (required for the eval runner)" >&2; exit 1; }

unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) capture below
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Allow overrides for testing.
SCENARIOS_DIR="${SCENARIOS_DIR:-$SCRIPT_DIR/scenarios}"
LIB_DIR="${LIB_DIR:-$SCRIPT_DIR/lib}"
ASSERTS_DIR="${ASSERTS_DIR:-$SCRIPT_DIR/asserts}"
SETUPS_DIR="${SETUPS_DIR:-$SCRIPT_DIR/setups}"

# Pre-flight: verify the Claude Code API answers before loading helpers.
# One turn only — it does not exercise --resume, so it cannot detect the
# sandboxed-transcript failure described above.
_probe_tmp=$(mktemp -d)
if ! "$LIB_DIR/claude-runner.sh" --probe --cwd "$_probe_tmp" 2>/dev/null; then
  rm -rf "$_probe_tmp"
  echo "error: Claude Code API is not accessible."
  echo "       Evals must run in an unsandboxed environment."
  echo "       If running inside Claude Code, disable sandbox mode first."
  exit 1
fi
rm -rf "$_probe_tmp"

EVAL_LIB_DIR="$LIB_DIR"
export EVAL_LIB_DIR

# shellcheck disable=SC1091
source "$LIB_DIR/setup.sh"

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

# Trials per scenario (pass^k). Override for a quick smoke run: EVAL_K=1.
K="${EVAL_K:-5}"
# setup_eval_repo cd's into each throwaway repo, so a relative keep dir would be
# written inside it and deleted with it: anchor it to where the run started.
case "${EVAL_KEEP_OUT:-}" in
  ''|/*) ;;
  *) EVAL_KEEP_OUT="$PWD/$EVAL_KEEP_OUT" ;;
esac
total=0
passed=0
failed=0

# The mean of the metrics in $1, one per line; empty when there are none. awk, not bash integer math: the mean and the ratio are fractions.
mean_of() {
  printf '%s' "$1" | awk 'NF { s += $1; n++ } END { if (n) printf "%.1f", s / n }'
}

# Runs one trial of the current scenario in the given arm (treatment|baseline).
# Sets trial_reason — empty on a pass, else why it failed — trial_metric, the
# assertion's efficiency metric (empty when it wrote none), and trial_error, set
# when the trial never reached grading (a broken fixture or runner, as opposed to
# the assertion failing): a baseline trial that errored produced no metric
# because it never ran, and must not read as a baseline that never found the fact.
run_trial() {
  local arm="$1" setup_out runner_err assert_out keep_dir
  trial_reason=""
  trial_error=""
  trial_metric=""
  setup_eval_repo "$initial_memory"

  # Per-turn transcripts, for assertions that must see what the agent said.
  EVAL_OUT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/gitlore-eval-out.XXXXXX")

  # Scenario fixture extension, before the agent runs. A non-zero exit here is
  # a broken fixture, not a graded failure — report it as its own reason so it
  # is never mistaken for the agent getting the flow wrong.
  if [ -n "$scenario_setup" ]; then
    setup_out=$( (cd "$EVAL_REPO" && bash "$SETUPS_DIR/$scenario_setup.sh") 2>&1 ) || \
      trial_reason="scenario setup '$scenario_setup' failed — ${setup_out//$'\n'/ }"
  fi

  # The agent starts with a clean parent: the fixture's memory commits would
  # otherwise show as `M memory` in the git status it sees.
  if [ -z "$trial_reason" ]; then
    setup_out=$(commit_eval_parent 2>&1) || \
      trial_reason="committing the parent failed — ${setup_out//$'\n'/ }"
  fi

  # Baseline: the same repo and fixture, gitlore removed from the agent's view.
  # After the fixture, which may rely on the plugin's own scripts.
  if [ -z "$trial_reason" ] && [ "$arm" = baseline ]; then
    setup_out=$(strip_gitlore_view 2>&1) || \
      trial_reason="stripping gitlore failed — ${setup_out//$'\n'/ }"
  fi
  [ -z "$trial_reason" ] || trial_error=1

  # Where the memory store stood before the agent touched anything. An
  # assertion of the form "nothing committed inside memory" cannot count
  # commits: install, setup_eval_repo and the scenario fixture each make their
  # own, and that baseline differs per scenario.
  if [ -z "$trial_error" ]; then
    git -C "$EVAL_REPO/memory" rev-parse HEAD > "$EVAL_OUT_DIR/memory-baseline"
  fi

  # Eval runner. Two turns when the scenario carries an approval message
  # (the memory-commit gate), one when it does not (add-tier, recall).
  #
  # {{EVAL_REPO}} in a prompt expands to the throwaway repo's path. A scenario
  # that has to name something the fixture created — a tier remote's URL — can
  # only learn its path at trial time, and telling the agent to go find it
  # would grade a search instead of the flow under test.
  if [ -z "$trial_error" ]; then
    prompt_expanded="${prompt//\{\{EVAL_REPO\}\}/$EVAL_REPO}"
    runner_args=(--cwd "$EVAL_REPO" --prompt "$prompt_expanded" --out-dir "$EVAL_OUT_DIR")
    [ -z "$approval" ] || runner_args+=(--approval "$approval")
    # The baseline's claude gets no gitlore command on PATH and neither variable
    # that points at the plugin, so nothing in its environment names gitlore.
    runner_env=(env "PATH=$PATH")
    if [ "$arm" = baseline ]; then
      runner_env=(env -u CLAUDE_PLUGIN_ROOT -u GITLORE_LAUNCHED "PATH=$(eval_path_without_gitlore)")
    fi
    runner_err=$("${runner_env[@]}" "$LIB_DIR/claude-runner.sh" "${runner_args[@]}" 2>&1 1>/dev/null) || {
      trial_reason="eval runner failed — ${runner_err//$'\n'/ }"
      trial_error=1
    }
  fi

  # Grade the flow. The assertion script grades everything after the turns
  # from the memory log and the transcript, and reports a failure by exiting
  # non-zero with the reason on stdout/stderr.
  if [ -z "$trial_error" ]; then
    assert_out=$(
      EVAL_REPO="$EVAL_REPO" EVAL_OUT_DIR="$EVAL_OUT_DIR" \
      EVAL_RUBRIC="$rubric" \
      PLUGIN_ROOT="$PLUGIN_ROOT" LIB_DIR="$LIB_DIR" \
      bash "$assert_script" 2>&1
    ) || trial_reason="${assert_out//$'\n'/ }"
  fi

  if [ -f "$EVAL_OUT_DIR/metric" ]; then
    trial_metric=$(cat "$EVAL_OUT_DIR/metric")
  fi

  # EVAL_KEEP_OUT=<dir> keeps the trial's out dir (transcript, turn texts) for
  # inspection under <dir>/<scenario file basename>/<arm>-<trial>/.
  if [ -n "${EVAL_KEEP_OUT:-}" ]; then
    keep_dir="$EVAL_KEEP_OUT/$(basename "$scenario_file" .json)/$arm-$trial"
    mkdir -p "$keep_dir"
    cp -R "$EVAL_OUT_DIR/." "$keep_dir/"
  fi
  rm -rf "$EVAL_OUT_DIR"
  teardown_eval_repo
}

for scenario_file in "$SCENARIOS_DIR"/*.json; do
  [ -f "$scenario_file" ] || continue

  total=$((total + 1))
  name=$(jq -r '.name' "$scenario_file")
  initial_memory=$(jq -r '.initial_memory' "$scenario_file")
  prompt=$(jq -r '.prompt' "$scenario_file")
  # Optional: a scenario with no approval gate is a single turn.
  approval=$(jq -r '.approval_message // ""' "$scenario_file")
  rubric=$(jq -r '.rubric // ""' "$scenario_file")
  # Which flow this scenario grades. The memory-commit chain is one flow among
  # several now (tiers, recall, add-tier), each with its own end state, so the
  # assertions live per-flow in asserts/ rather than inline here.
  assert=$(jq -r '.assert // "memory-commit"' "$scenario_file")
  # Optional fixture extension, run after setup_eval_repo with cwd = $EVAL_REPO:
  # mounting a tier, seeding a remote, planting a memory body to recall.
  scenario_setup=$(jq -r '.setup // ""' "$scenario_file")
  # Optional: `"baseline": {"max_ratio": N}` adds the baseline arm, and the ratio
  # the treatment's mean metric may reach against the baseline's. A scenario whose
  # assertion needs a gitlore command fails its baseline by construction, and one
  # that guards against gitlore over-reach asks the wrong question of it.
  max_ratio=$(jq -r '(.baseline | objects | .max_ratio) // ""' "$scenario_file")

  printf '📝 Scenario: %s\n\n' "$name"

  # A scenario naming an assertion that is missing or not executable is a broken
  # scenario, not a passing one. Fail it loudly rather than skip it — an eval
  # that quietly grades nothing is worse than one that is red.
  assert_script="$ASSERTS_DIR/$assert.sh"
  if [ ! -x "$assert_script" ]; then
    printf "  ${RED}✗ Scenario FAILED${NC} (no executable assertion at %s)\n\n" "$assert_script"
    failed=$((failed + 1))
    continue
  fi

  # Treatment arm: the repo as gitlore ships it. Baseline arm (opt-in, see
  # max_ratio): the same repo and fixture with gitlore removed from the agent's
  # view. The same assertion runs in both and writes a metric, the cost of reaching
  # the fact. Baseline trials are not graded pass/fail: the scenario passes when the
  # treatment passes every trial and its mean metric is at most max_ratio times the
  # baseline's mean, taken over the baseline trials that produced one. A baseline
  # that produced none never found the fact, and passes the ratio outright.
  trial_passes=0
  trial_fails=0
  base_errors=0
  treat_metrics=""
  base_metrics=""

  for trial in $(seq 1 "$K"); do
    run_trial treatment
    if [ -z "$trial_reason" ]; then
      printf "  ${GREEN}✓${NC} Run %d: PASS" "$trial"
      trial_passes=$((trial_passes + 1))
      [ -z "$trial_metric" ] || printf ' (metric %s)' "$trial_metric"
      printf '\n'
    else
      printf "  ${RED}✗${NC} Run %d: FAIL (%s)\n" "$trial" "$trial_reason"
      trial_fails=$((trial_fails + 1))
    fi
    [ -z "$trial_metric" ] || treat_metrics+="$trial_metric"$'\n'
  done

  for trial in $(seq 1 "$K"); do
    [ -n "$max_ratio" ] || break
    run_trial baseline
    if [ -n "$trial_error" ]; then
      printf "  ${RED}✗${NC} Baseline %d: ERROR (%s)\n" "$trial" "$trial_reason"
      base_errors=$((base_errors + 1))
    elif [ -n "$trial_metric" ]; then
      printf '  Baseline %d: metric %s\n' "$trial" "$trial_metric"
      base_metrics+="$trial_metric"$'\n'
    else
      printf '  Baseline %d: no metric, the canary never arrived\n' "$trial"
    fi
  done

  counts=$(printf 'treatment %d/%d' "$trial_passes" "$K")
  printf '\n'
  if [ "$trial_fails" -gt 0 ]; then
    printf "  ${RED}✗ Scenario FAILED${NC} (%s)\n\n" "$counts"
    failed=$((failed + 1))
  elif [ -z "$max_ratio" ]; then
    printf "  ${GREEN}✓ Scenario PASSED${NC} (%s)\n\n" "$counts"
    passed=$((passed + 1))
  elif [ "$base_errors" -gt 0 ]; then
    printf "  ${RED}✗ Scenario FAILED${NC} (%s; %d baseline trials errored, so the baseline proves nothing)\n\n" "$counts" "$base_errors"
    failed=$((failed + 1))
  else
    treat_mean=$(mean_of "$treat_metrics")
    base_mean=$(mean_of "$base_metrics")
    if [ -z "$base_mean" ]; then
      printf "  ${GREEN}✓ Scenario PASSED${NC} (%s; the baseline never found the fact in %d trials)\n\n" "$counts" "$K"
      passed=$((passed + 1))
    else
      ratio=$(awk -v t="$treat_mean" -v b="$base_mean" 'BEGIN { printf "%.2f", t / b }')
      detail=$(printf '%s; mean metric %s vs baseline %s, ratio %s, max %s' "$counts" "$treat_mean" "$base_mean" "$ratio" "$max_ratio")
      if awk -v t="$treat_mean" -v b="$base_mean" -v m="$max_ratio" 'BEGIN { exit !(t <= m * b) }'; then
        printf "  ${GREEN}✓ Scenario PASSED${NC} (%s)\n\n" "$detail"
        passed=$((passed + 1))
      else
        printf "  ${RED}✗ Scenario FAILED${NC} (%s: gitlore's route is not cheap enough against the baseline)\n\n" "$detail"
        failed=$((failed + 1))
      fi
    fi
  fi
done

printf '=== Results: %d/%d scenarios passed' "$passed" "$total"
printf ' ===\n'
[ "$failed" -eq 0 ]
