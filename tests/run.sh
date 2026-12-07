#!/bin/sh
# tests/run.sh: runs the module's unit tests, then builds and runs every
# test program in tests/, on Linux (or anywhere with a POSIX shell).
#
#   tests/run.sh             with the rig on the PATH
#   RIG=path/to/rig tests/run.sh
#
# It first runs rig fetch, which puts the libraries rig.lock names (utf8)
# in the cache, going to the network only for one the cache hasn't got.
# Each tests/NAME.rig is then built into build/tests/NAME, from the
# repository's root, whose rig.lock lets the tests #import "json";, and
# run. A test prints its failures and a last line of counts, and exits
# with status 1 when a check fails or memory isn't freed
# (tests/support/check.rig). The script exits with status 1 when any test
# fails to build or run.
#
# The unit tests are the module's #test procedures (src/tests.rig), which
# `rig test .` builds into .build/json-test and runs, after the fetch; they
# count as one more test program.

RIG="${RIG:-rig}"
# A path is taken from the current directory, before the script moves to
# the root.
case "$RIG" in
    */*) RIG="$(cd "$(dirname "$RIG")" && pwd)/$(basename "$RIG")" ;;
esac
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/tests

"$RIG" version || { echo "run.sh: can't run '$RIG'; set RIG to rig's path" >&2; exit 1; }
"$RIG" fetch || { echo "run.sh: rig fetch couldn't put json's dependencies in the cache" >&2; exit 1; }

failed=0
total=1
if ! "$RIG" test .; then
    echo "unit tests: failed"
    failed=1
fi
for source in tests/*.rig; do
    name=$(basename "$source" .rig)
    total=$((total + 1))
    if ! "$RIG" build "$source" -o "build/tests/$name" --quiet; then
        echo "$name: doesn't build"
        failed=$((failed + 1))
        continue
    fi
    if ! "./build/tests/$name"; then
        failed=$((failed + 1))
    fi
done

if [ "$failed" -ne 0 ]; then
    echo "$failed of $total test programs failed"
    exit 1
fi
echo "all $total test programs passed"
