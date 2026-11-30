#!/usr/bin/env bats
# run-evals.sh's scenario dispatch: which assertion runs, which fixture runs,
# and what reaches the agent.
#
# Driven against stub lib/ scenarios/ asserts/ setups/ directories rather than
# the real ones. The scenario loop is worth testing on its own — a dispatch bug
# grades the wrong flow, or grades nothing, and either way the suite still says
# "passed".

# shellcheck source=tests/helpers/run-asserts.bash
source "$BATS_TEST_DIRNAME/../../helpers/run-asserts.bash"

RUN_EVALS="$BATS_TEST_DIRNAME/../run-evals.sh"

setup() {
  STUB="$BATS_TEST_TMPDIR/stub"
  mkdir -p "$STUB/lib" "$STUB/scenarios" "$STUB/asserts" "$STUB/setups"
  LOG="$BATS_TEST_TMPDIR/log"
  export LOG

  # Stub lib: no install, no API. setup_eval_repo makes just enough repo for the
  # baseline capture (a memory store with one commit).
  cat > "$STUB/lib/setup.sh" <<'EOF'
PLUGIN_ROOT="${PLUGIN_ROOT:-/nonexistent}"
setup_eval_repo() {
  EVAL_REPO="$(mktemp -d "${TMPDIR:-/tmp}/dispatch-eval.XXXXXX")"
  export EVAL_REPO
  mkdir -p "$EVAL_REPO/memory"
  git init -q -b main "$EVAL_REPO/memory"
  git -C "$EVAL_REPO/memory" config user.email e@x.com
  git -C "$EVAL_REPO/memory" config user.name E
  printf '%s\n' "$1" > "$EVAL_REPO/memory/MEMORY.md"
  git -C "$EVAL_REPO/memory" add -A
  git -C "$EVAL_REPO/memory" commit -q -m initial
  cd "$EVAL_REPO"   # as the real one does: run-evals.sh runs on inside the repo
}
teardown_eval_repo() { [ -z "${EVAL_REPO:-}" ] || rm -rf "$EVAL_REPO"; }
# The arm's own steps, as marks in the log: the real ones are covered in setup.bats.
commit_eval_parent() { printf '%s\n' PARENT >> "$LOG"; }
strip_gitlore_view() { printf '%s\n' STRIP >> "$LOG"; : > "$EVAL_REPO/.baseline-arm"; }
eval_path_without_gitlore() { printf '%s' "$PATH:/stripped"; }
EOF

  # Stub runner: records argv and which PATH it got, satisfies the pre-flight probe,
  # writes nothing. RUNNER_FAIL_BASELINE makes the baseline arm's runner fail.
  cat > "$STUB/lib/claude-runner.sh" <<'EOF'
#!/usr/bin/env bash
case " $* " in *" --probe "*) exit 0 ;; esac
printf '%s\n' "RUNNER $*" >> "$LOG"
printf '%s\n' "env root=${CLAUDE_PLUGIN_ROOT-unset} launched=${GITLORE_LAUNCHED-unset}" >> "$LOG.env"
case ":$PATH:" in
  *:/stripped:*)
    printf '%s\n' "RUNNER-STRIPPED-PATH" >> "$LOG"
    [ -z "${RUNNER_FAIL_BASELINE:-}" ] || { echo "claude crashed" >&2; exit 1; }
    ;;
esac
exit 0
EOF
  chmod +x "$STUB/lib/claude-runner.sh"
}

_scenario() { printf '%s\n' "$2" > "$STUB/scenarios/$1.json"; }

# A stub assertion passes unless its body exits first; the body, when given, runs
# first. It then writes the trial's metric, popped from the arm's list set by
# _metrics (a "-" entry writes none), as the recall assertion does. The stripping
# stub marks the baseline repo.
_assert() {
  # Single quotes throughout the generated bodies: $LOG and $EVAL_OUT_DIR must be
  # expanded by the stub when run-evals runs it, not here.
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "ASSERT %s" >> "$LOG"\n' "$1" > "$STUB/asserts/$1.sh"
  cat >> "$STUB/asserts/$1.sh" <<'EOF'
arm=treatment
[ ! -e "$EVAL_REPO/.baseline-arm" ] || arm=baseline
f="$BATS_TEST_TMPDIR/metrics-$arm"
if [ -s "$f" ]; then
  m=$(head -n 1 "$f")
  tail -n +2 "$f" > "$f.rest" && mv "$f.rest" "$f"
  [ "$m" = - ] || printf '%s\n' "$m" > "$EVAL_OUT_DIR/metric"
fi
EOF
  printf '%s\n' "${2:-true}" >> "$STUB/asserts/$1.sh"
  chmod +x "$STUB/asserts/$1.sh"
}

# The metrics the next trials of an arm write, one per trial, "-" for none.
_metrics() {
  local arm="$1"
  shift
  printf '%s\n' "$@" > "$BATS_TEST_TMPDIR/metrics-$arm"
}

_run_evals() {
  run env EVAL_K=1 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" \
      bash "$RUN_EVALS"
}

@test "dispatch: a scenario with no assert field grades memory-commit" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p"}'
  _run_evals
  assert_ok
  assert_grep -qx "ASSERT memory-commit" "$LOG"
}

@test "dispatch: a scenario's assert field selects its assertion script" {
  _assert memory-commit
  _assert add-tier
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","assert":"add-tier"}'
  _run_evals
  assert_ok
  assert_grep -qx "ASSERT add-tier" "$LOG"
  refute_grep -qx "ASSERT memory-commit" "$LOG"
}

# An eval that quietly grades nothing is worse than one that is red.
@test "dispatch: a scenario naming a missing assertion fails, it does not skip" {
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","assert":"nope"}'
  _run_evals
  assert_fails "no executable assertion" "0/1 scenarios passed"
}

@test "dispatch: a non-executable assertion script fails the scenario" {
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUB/asserts/limp.sh"
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","assert":"limp"}'
  _run_evals
  assert_fails "no executable assertion"
}

@test "dispatch: the assertion's non-zero exit fails the trial with its own text" {
  _assert memory-commit 'echo "the tier never mounted"; exit 1'
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p"}'
  _run_evals
  assert_fails "the tier never mounted"
}

@test "dispatch: a scenario's setup field runs its fixture before the agent" {
  _assert memory-commit
  # shellcheck disable=SC2016  # $PWD/$LOG belong to the generated stub
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "SETUP $PWD" >> "$LOG"\n' > "$STUB/setups/tiered.sh"
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","setup":"tiered"}'
  _run_evals
  assert_ok
  # Ordering matters: the fixture must be in place before the agent starts.
  run grep -n "SETUP\|RUNNER" "$LOG"
  [[ "${lines[0]}" =~ SETUP ]]
  [[ "${lines[1]}" =~ RUNNER ]]
  # …and it runs inside the throwaway repo, so its paths are plain and relative.
  assert_grep -q "SETUP .*dispatch-eval" "$LOG"
}

# A broken fixture and a failed flow are different problems with different fixes;
# reporting them the same way sends the reader to the wrong place.
@test "dispatch: a failing setup is reported as a setup failure, not a flow failure" {
  _assert memory-commit
  printf '#!/usr/bin/env bash\necho "no tier remote"; exit 1\n' > "$STUB/setups/tiered.sh"
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","setup":"tiered"}'
  _run_evals
  assert_fails "scenario setup 'tiered' failed" "no tier remote"
  # The agent must not have run against a fixture that never came up.
  refute_grep -q RUNNER "$LOG"
}

@test "dispatch: {{EVAL_REPO}} in a prompt expands to the trial's repo" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"mount {{EVAL_REPO}}/.tier-remote.git"}'
  _run_evals
  assert_ok
  assert_grep -q "mount /.*dispatch-eval.*/.tier-remote.git" "$LOG"
  refute_grep -q "{{EVAL_REPO}}" "$LOG"
}

@test "dispatch: a scenario without approval_message runs one turn" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p"}'
  _run_evals
  assert_ok
  refute_grep -q -- "--approval" "$LOG"
}

@test "dispatch: a scenario with approval_message passes it through" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","approval_message":"go ahead"}'
  _run_evals
  assert_ok
  assert_grep -q -- "--approval go ahead" "$LOG"
}

@test "dispatch: the memory baseline is captured after the fixture, not before" {
  # shellcheck disable=SC2016  # expanded by the generated assertion, not here
  _assert memory-commit 'echo "baseline=$(cat "$EVAL_OUT_DIR/memory-baseline")" >> "$LOG"'
  cat > "$STUB/setups/tiered.sh" <<'EOF'
#!/usr/bin/env bash
printf 'fixture\n' >> memory/MEMORY.md
git -C memory add -A
git -C memory commit -q -m "fixture commit"
git -C memory rev-parse HEAD > "$LOG.fixture-head"
EOF
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","setup":"tiered"}'
  _run_evals
  assert_ok
  assert_grep -qx "baseline=$(cat "$LOG.fixture-head")" "$LOG"
}

# The baseline arm: the same repo and fixture with gitlore removed from the
# agent's view, graded by the same assertion. A scenario opts in with
# "baseline": {"max_ratio": N}.

@test "dispatch: a scenario without the baseline field runs no baseline trials and passes on the treatment alone" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p"}'
  run env EVAL_K=2 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  [[ "$output" == *"Scenario PASSED"*"(treatment 2/2)"* ]]
  [[ "$output" != *"baseline"* && "$output" != *"Baseline"* ]]
  [ "$(grep -c '^STRIP$' "$LOG")" -eq 0 ]
  [ "$(grep -c '^RUNNER-STRIPPED-PATH$' "$LOG")" -eq 0 ]
  [ "$(grep -c '^RUNNER ' "$LOG")" -eq 2 ]
}

@test "dispatch: a treatment failure without a baseline is still a failure" {
  _assert memory-commit 'echo "the flow broke"; exit 1'
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p"}'
  _run_evals
  assert_fails "Scenario FAILED" "(treatment 0/1)" "the flow broke"
}

@test "dispatch: each scenario runs K treatment trials then K baseline trials" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  run env EVAL_K=2 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  run grep -v '^ASSERT' "$LOG"
  # PARENT RUNNER per treatment trial; PARENT STRIP RUNNER RUNNER-STRIPPED-PATH per baseline trial.
  [ "${lines[0]}" = PARENT ]
  [[ "${lines[1]}" == RUNNER* ]]
  [ "${lines[2]}" = PARENT ]
  [[ "${lines[3]}" == RUNNER* ]]
  [ "${lines[4]}" = PARENT ]
  [ "${lines[5]}" = STRIP ]
  [ "${lines[7]}" = RUNNER-STRIPPED-PATH ]
  [ "${lines[8]}" = PARENT ]
  [ "${lines[9]}" = STRIP ]
  [ "${#lines[@]}" -eq 12 ]
}

@test "dispatch: the same assertion grades both arms" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  [ "$(grep -cx 'ASSERT memory-commit' "$LOG")" -eq 2 ]
}

@test "dispatch: the parent is committed after the fixture, and the baseline is stripped after that, before the agent" {
  _assert memory-commit
  # shellcheck disable=SC2016  # $LOG belongs to the generated stub
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" SETUP >> "$LOG"\n' > "$STUB/setups/tiered.sh"
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","setup":"tiered","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  run grep -v '^ASSERT' "$LOG"
  [ "${lines[0]}" = SETUP ]
  [ "${lines[1]}" = PARENT ]
  [[ "${lines[2]}" == RUNNER* ]]
  [ "${lines[3]}" = SETUP ]
  [ "${lines[4]}" = PARENT ]
  [ "${lines[5]}" = STRIP ]
  [[ "${lines[6]}" == RUNNER* ]]
  [ "${lines[7]}" = RUNNER-STRIPPED-PATH ]
}

@test "dispatch: the ratio passes when the treatment's mean is at most max_ratio times the baseline's, and shows both means" {
  _assert memory-commit
  _metrics treatment 100 300
  _metrics baseline 400 400
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  run env EVAL_K=2 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  [[ "$output" == *"Scenario PASSED"*"treatment 2/2; mean metric 200.0 vs baseline 400.0, ratio 0.50, max 0.75"* ]]
  [[ "$output" == *"1/1 scenarios passed"* || "$output" == *"1/1 scenarios passed ==="* ]]
}

@test "dispatch: the ratio fails when the treatment's mean exceeds max_ratio times the baseline's" {
  _assert memory-commit
  _metrics treatment 180
  _metrics baseline 200
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_fails "Scenario FAILED" "ratio 0.90, max 0.75" "mean metric 180.0 vs baseline 200.0" "0/1 scenarios passed"
}

@test "dispatch: a ratio exactly at max_ratio passes" {
  _assert memory-commit
  _metrics treatment 150
  _metrics baseline 200
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
}

@test "dispatch: the baseline mean is taken over the trials that produced a metric" {
  _assert memory-commit
  _metrics treatment 100 100
  _metrics baseline - 400
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  run env EVAL_K=2 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  [[ "$output" == *"vs baseline 400.0, ratio 0.25"* ]]
  [[ "$output" == *"Baseline 1: no metric"* ]]
}

@test "dispatch: a baseline with no metric in any trial passes the scenario outright" {
  _assert memory-commit
  _metrics treatment 100
  _metrics baseline -
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  [[ "$output" == *"Scenario PASSED"*"the baseline never found the fact in 1 trials"* ]]
}

@test "dispatch: a baseline trial's assertion failing is not graded" {
  # shellcheck disable=SC2016 # expanded by the assert script, not here
  _assert memory-commit 'echo "no gitlore, no recall"; [ ! -e "$EVAL_REPO/.baseline-arm" ] || exit 1'
  _metrics treatment 100
  _metrics baseline 400
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  [[ "$output" == *"Baseline 1: metric 400"* ]]
}

@test "dispatch: a treatment failure is a failure whatever the metrics say" {
  _assert memory-commit 'echo "the flow broke"; exit 1'
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_fails "Scenario FAILED" "(treatment 0/1)" "the flow broke"
}

# A baseline trial that never reached grading is not a baseline that failed.
@test "dispatch: a baseline arm whose runner crashes fails the scenario, it does not count as a discriminating failure" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  run env EVAL_K=1 RUNNER_FAIL_BASELINE=1 LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_fails "Baseline 1: ERROR" "claude crashed" "baseline trials errored"
  [[ "$output" != *"FAIL as expected"* ]]
}

@test "dispatch: only the baseline's agent gets the stripped PATH" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  [ "$(grep -c '^RUNNER-STRIPPED-PATH$' "$LOG")" -eq 1 ]
  [ "$(grep -c '^RUNNER ' "$LOG")" -eq 2 ]
}

@test "dispatch: the baseline's agent gets neither CLAUDE_PLUGIN_ROOT nor GITLORE_LAUNCHED, the treatment's keeps both" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  run env EVAL_K=1 CLAUDE_PLUGIN_ROOT=/p GITLORE_LAUNCHED=1 LIB_DIR="$STUB/lib" \
      SCENARIOS_DIR="$STUB/scenarios" ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" \
      bash "$RUN_EVALS"
  assert_ok
  [ "$(sed -n 1p "$LOG.env")" = "env root=/p launched=1" ]
  [ "$(sed -n 2p "$LOG.env")" = "env root=unset launched=unset" ]
}

@test "dispatch: EVAL_KEEP_OUT copies each trial's out dir under <scenario>/<arm>-<trial>/" {
  # shellcheck disable=SC2016 # expanded by the assert script, not here
  _assert memory-commit 'echo seen > "$EVAL_OUT_DIR/turn1.txt"'
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  KEEP="$BATS_TEST_TMPDIR/keep dir"
  run env EVAL_K=2 EVAL_KEEP_OUT="$KEEP" LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  for t in treatment-1 treatment-2 baseline-1 baseline-2; do
    [ "$(cat "$KEEP/01/$t/turn1.txt")" = seen ]
    [ -f "$KEEP/01/$t/memory-baseline" ]
  done
}

@test "dispatch: a relative EVAL_KEEP_OUT is kept relative to where the run started" {
  # shellcheck disable=SC2016 # expanded by the assert script, not here
  _assert memory-commit 'echo seen > "$EVAL_OUT_DIR/turn1.txt"'
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  mkdir -p "$BATS_TEST_TMPDIR/start"
  cd "$BATS_TEST_TMPDIR/start"
  run env EVAL_K=1 EVAL_KEEP_OUT="keep rel" LIB_DIR="$STUB/lib" SCENARIOS_DIR="$STUB/scenarios" \
      ASSERTS_DIR="$STUB/asserts" SETUPS_DIR="$STUB/setups" bash "$RUN_EVALS"
  assert_ok
  [ "$(cat "$BATS_TEST_TMPDIR/start/keep rel/01/treatment-1/turn1.txt")" = seen ]
}

@test "dispatch: without EVAL_KEEP_OUT nothing is kept" {
  _assert memory-commit
  _scenario 01 '{"name":"n","initial_memory":"# m","prompt":"p","baseline":{"max_ratio":0.75}}'
  _run_evals
  assert_ok
  [ ! -e "$BATS_TEST_TMPDIR/keep dir" ]
}
