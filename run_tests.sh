reportPath=$1
# Nothing but the report directory is passed on, so no argument can override
# the excluded tags (constitution 3.1).

# `1.x / Unit Tests` runs the suite in legs (#2034). Each leg is given
# TEST_TOTAL_SHARDS and TEST_SHARD_INDEX (zero-based) and runs one slice of the
# test files. Leave both unset locally: the run is then the whole suite, with
# the command it always had.
#
# Files, not `flutter test --total-shards`: that splits each file's tests after
# the file is loaded, so every leg would still compile every file. The list is
# what `flutter test` finds with no path, every `*_test.dart` under test/,
# byte-sorted and dealt out in turn, so each file runs in exactly one leg.
#
# Plain sh, like the rest of this script, which has no #! line.
set --
if [ -n "$TEST_TOTAL_SHARDS$TEST_SHARD_INDEX" ]; then
  case "$TEST_TOTAL_SHARDS" in '' | *[!0-9]*) bad_shard=1 ;; esac
  case "$TEST_SHARD_INDEX" in '' | *[!0-9]*) bad_shard=1 ;; esac
  if [ -n "$bad_shard" ] || [ "$TEST_TOTAL_SHARDS" -lt 1 ] ||
    [ "$TEST_SHARD_INDEX" -ge "$TEST_TOTAL_SHARDS" ]; then
    echo "TEST_TOTAL_SHARDS='$TEST_TOTAL_SHARDS' TEST_SHARD_INDEX='$TEST_SHARD_INDEX':" \
      'set both, with 0 <= TEST_SHARD_INDEX < TEST_TOTAL_SHARDS.' >&2
    exit 2
  fi
  # No test path has a space or a wildcard in it; `set -f` keeps a wildcard
  # from expanding all the same.
  set -f
  set -- $(find test -type f -name '*_test.dart' | LC_ALL=C sort |
    awk -v n="$TEST_TOTAL_SHARDS" -v i="$TEST_SHARD_INDEX" '(NR - 1) % n == i')
  set +f
  # Given no path, `flutter test` would run the whole suite under one leg's name.
  if [ $# -eq 0 ]; then
    echo "Leg $TEST_SHARD_INDEX of $TEST_TOTAL_SHARDS has no test files." >&2
    exit 2
  fi
  echo "Leg $TEST_SHARD_INDEX of $TEST_TOTAL_SHARDS (zero-based): $# test files"
fi

echo "*********************Running Tests********************"
# layout-gate is the layout gate (#1802 P3), which CI runs in jobs of its own;
# run it with `flutter test --tags layout-gate --exclude-tags="golden||loc"`.
# One --exclude-tags only: a second would replace the first.
flutter test --file-reporter json:$reportPath/tests.json --exclude-tags="golden||loc||layout-gate" "$@"
if ! dart test_scripts/test_result_parser.dart $reportPath/tests.json $reportPath/app-test-reports.html; then
  echo 'Test failed!******************************************'
  exit 1
else
  echo 'Test passed!******************************************'
fi