#!/usr/bin/env bash
set -euo pipefail

shard=${1:?Specify unit, p0, simulator-a or simulator-b}
shift

# Shard B runs the complementary UI tests and all App unit tests.
# Use hosted test durations when moving cases into or out of this list.
shard_a_cases=(
  testCelebrationReplaysOnlyWhileTheLatestSolveQualifies
  testClearingResultsRequiresCountdownAndResetsSettingsNavigation
  testDCTimerImportOpensFilesAndCanBeCancelled
  testDCTimerImportPreviewsAppendsAndCanBeUndoneAfterRelaunch
  testFormulaHintsShowSolutionsForCurrentScramble
  testLandscapeLongestTimerAndSummary
  testLandscapeNavigationAndCenteredTimer
  testLandscapePageEdgesAlignInBothDirections
  testManualEntryCanCancelAndSaveAPenalizedResult
  testCombinedPersonalBestToastAppearsAtTheBottom
  testPortraitSolveListKeepsPickersFixedWhileScrolling
  testTimerSwipeShortcutsPersistAndUseTheExistingSolveFlows
)

case "$shard" in
  unit)
    selectors=(-only-testing:CubeginTests)
    ;;
  p0)
    selectors=(-only-testing:CubeginUITests/SolveFlowTests/testTimedSolveAndPenaltySurviveRelaunch)
    ;;
  simulator-a)
    selectors=()
    case_option=-only-testing
    ;;
  simulator-b)
    selectors=(-only-testing:CubeginTests -only-testing:CubeginUITests)
    case_option=-skip-testing
    ;;
  *)
    echo "Unknown simulator shard: $shard" >&2
    exit 2
    ;;
esac

if [[ -n "${case_option:-}" ]]; then
  for test_case in "${shard_a_cases[@]}"; do
    selectors+=("$case_option:CubeginUITests/SolveFlowTests/$test_case")
  done
fi

if [[ -n "${CUBEGIN_TEST_PRODUCTS:-}" ]]; then
  shopt -s nullglob
  plans=("$CUBEGIN_TEST_PRODUCTS"/*.xctestrun)
  if [[ "${#plans[@]}" != 1 ]]; then
    echo "Expected exactly one .xctestrun in $CUBEGIN_TEST_PRODUCTS" >&2
    exit 1
  fi
  set -- -xctestrun "${plans[0]}" "$@"
fi

exec xcodebuild "$@" -parallel-testing-enabled NO "${selectors[@]}" test-without-building
