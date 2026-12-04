#!/usr/bin/env bash
# Prints (one per line) the xcodebuild test-selection arguments for the shots job and records the requested
# classes in build/ui-test-classes.txt for ci/check-ui-tests-ran.sh.
#   Filter: the shots_only dispatch input (SHOTS_ONLY_INPUT), else "[shots:A,B]" in the commit message (COMMIT_MSG).
#   Entries are UI test classes (or Class/testMethod) of PixlAudioUITests.
#   - On branches a filter runs just those classes; no filter runs every class.
#   - main always runs every class (the filter is ignored there, except as below).
#   - Opt-in classes (TransitionPerformanceTests: slow performance measurements, not screenshots) are skipped
#     whenever every class runs, unless the filter names them explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
opt_in_classes=(TransitionPerformanceTests MenuRecordingTests)

filter="${SHOTS_ONLY_INPUT:-}"
if [ -z "$filter" ]; then
  filter="$(printf '%s' "${COMMIT_MSG:-}" | grep -o '\[shots:[^]]*\]' | head -1 | sed 's/^\[shots://; s/\]$//' || true)"
fi
entries=()
if [ -n "$filter" ]; then
  IFS=',' read -ra raw <<< "$filter"
  for e in ${raw[@]+"${raw[@]}"}; do
    e="$(printf '%s' "$e" | tr -d '[:space:]')"
    [ -z "$e" ] && continue
    if [[ "$e" =~ ^[A-Za-z0-9_]+(/[A-Za-z0-9_]+)?$ ]]; then
      entries+=("$e")
    else
      echo "::warning::ignoring invalid [shots:] entry '$e' (expected Class or Class/testMethod)" >&2
    fi
  done
fi
named() { local c; for c in "${entries[@]+"${entries[@]}"}"; do [ "${c%%/*}" = "$1" ] && return 0; done; return 1; }

mkdir -p build
: > build/ui-test-classes.txt
full_run=1
if [ ${#entries[@]} -gt 0 ] && [ "${GITHUB_REF:-}" != "refs/heads/main" ]; then full_run=0; fi

# A full run is split into shards (SHOTS_SHARD="i/N", set by ci.yml): one run of every class took ~225 min on the
# hosted runner (run 47240287432 hit the step's 160-minute limit with a third of the classes still to go). Classes
# come from UITests/*.swift (a file that extends a class adds its tests to that class), weighed by their test count
# × ci/shots-timings.txt, and dealt heaviest first to the lightest shard. Every class lands in exactly one shard, so
# a new class is never dropped; its shard is printed in the log.
if [ "$full_run" = 1 ] && [ -n "${SHOTS_SHARD:-}" ]; then
  if ! [[ "$SHOTS_SHARD" =~ ^([0-9]+)/([0-9]+)$ ]] || [ "${BASH_REMATCH[1]}" -lt 1 ] \
     || [ "${BASH_REMATCH[1]}" -gt "${BASH_REMATCH[2]}" ]; then
    echo "::error::SHOTS_SHARD must be i/N with 1 <= i <= N (got '$SHOTS_SHARD')" >&2; exit 2
  fi
  shard="${BASH_REMATCH[1]}"; shards="${BASH_REMATCH[2]}"
  # Opt-in classes stay out unless the filter names them (as below for an unsharded run).
  skip_classes=()
  for c in "${opt_in_classes[@]}"; do named "$c" || skip_classes+=("$c"); done
  plan="$(
    for f in UITests/*.swift; do
      name="$(grep -oE '^[[:space:]]*(final[[:space:]]+)?(class|extension)[[:space:]]+[A-Za-z0-9_]+' "$f" | head -1 | awk '{print $NF}')"
      [ -n "$name" ] || continue
      printf '%s %s\n' "$name" "$(grep -cE 'func test[A-Za-z0-9_]*\(' "$f" || true)"
    done | awk -v optin="${skip_classes[*]+${skip_classes[*]}}" -v shards="$shards" -v timings="ci/shots-timings.txt" '
      BEGIN {
        n = split(optin, o, " "); for (i = 1; i <= n; i++) skip[o[i]] = 1
        while ((getline line < timings) > 0) { if (line ~ /^#/ || line == "") continue; split(line, p, " "); per[p[1]] = p[2] }
      }
      { tests[$1] += $2 }
      END {
        for (c in tests) {
          if (c in skip || tests[c] == 0) continue
          w[c] = tests[c] * ((c in per) ? per[c] : 30); names[++m] = c
        }
        # Heaviest first (ties by name, so the split is the same on every runner).
        for (i = 1; i <= m; i++) for (j = i + 1; j <= m; j++)
          if (w[names[j]] > w[names[i]] || (w[names[j]] == w[names[i]] && names[j] < names[i])) { t = names[i]; names[i] = names[j]; names[j] = t }
        for (s = 1; s <= shards; s++) load[s] = 0
        for (i = 1; i <= m; i++) {
          best = 1; for (s = 2; s <= shards; s++) if (load[s] < load[best]) best = s
          load[best] += w[names[i]]; printf "%d %s %d\n", best, names[i], w[names[i]]
        }
      }')"
  echo "UI tests: shard $shard of $shards (estimated seconds per shard:" \
    "$(echo "$plan" | awk -v n="$shards" '{l[$1]+=$3} END {for (s = 1; s <= n; s++) printf "%s%d", (s > 1 ? " / " : ""), l[s]}'))" >&2
  echo "$plan" | awk '{printf "  shard %d: %s (~%d s)\n", $1, $2, $3}' >&2
  mine="$(echo "$plan" | awk -v s="$shard" '$1 == s {print $2}')"
  if [ -z "$mine" ]; then echo "::error::shard $shard of $shards has no UI test classes" >&2; exit 2; fi
  for c in $mine; do
    echo "-only-testing:PixlAudioUITests/$c"
    echo "$c" >> build/ui-test-classes.txt
  done
  exit 0
fi

if [ "$full_run" = 0 ]; then
  for e in "${entries[@]}"; do
    echo "-only-testing:PixlAudioUITests/$e"
    echo "${e%%/*}" >> build/ui-test-classes.txt
  done
  echo "UI tests: only ${entries[*]}" >&2
else
  # Every UI test class: skip the unit-test bundle instead of -only-testing the UI bundle, so the -skip-testing of
  # opt-in classes below is not overridden (xcodebuild gives -only-testing precedence over -skip-testing).
  echo "-skip-testing:PixlAudioTests"
  skipped=()
  for c in "${opt_in_classes[@]}"; do
    if named "$c"; then continue; fi
    echo "-skip-testing:PixlAudioUITests/$c"
    skipped+=("$c")
  done
  echo "UI tests: every class${skipped[0]+ except ${skipped[*]}}" >&2
fi
