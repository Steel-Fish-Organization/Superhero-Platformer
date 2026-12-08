#!/usr/bin/env bash
# Runs every test suite. From the project folder:
#
#     tools/tests/run_all.sh [path-to-godot]
#
# Each suite drives the real game headlessly and prints PASS/FAIL per check. The
# smoke_* ones change scenes for real, walking whole runs. A script error counts
# as a failure: it cuts a suite's checks short without failing any of them.
set -u
GODOT="${1:-godot}"
status=0

for suite in tools/tests/test_*.gd tools/tests/smoke_*.gd; do
    name="$(basename "$suite" .gd)"
    output="$("$GODOT" --headless --fixed-fps 60 --path . --script "$suite" 2>&1)"
    passed="$(grep -c '^PASS' <<< "$output" || true)"
    failed="$(grep -cE '^FAIL|^SCRIPT ERROR' <<< "$output" || true)"
    # A suite that crashed never prints its tally: that's a failure too.
    if ! grep -q 'failure(s)' <<< "$output"; then
        failed=$((failed + 1))
        output="$output"$'\n'"FAIL  $name crashed or never finished"
    fi
    printf '%-16s %2s passed, %2s failed\n' "$name" "$passed" "$failed"
    if [ "$failed" != "0" ]; then
        grep -E '^FAIL|^SCRIPT ERROR' <<< "$output" | sed 's/^/    /'
        status=1
    fi
done

exit $status
