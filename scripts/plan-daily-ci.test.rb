require 'minitest/autorun'
require_relative 'plan-daily-ci'

class PlanDailyCiTest < Minitest::Test
  def test_paths_use_the_existing_workflow_includes_and_exclusions
    assert_equal [], affected_product_workflows(['README.md', 'docs/ci.md'])
    assert_equal ['apple'], affected_product_workflows(['apps/ios/Cubegin/CubeginApp.swift'])
    assert_equal ['apple'], affected_product_workflows(['apps/ios/CHANGELOG.md'])
    assert_equal ['web'], affected_product_workflows(['apps/ios/Design/LegacyIcons/brand/svg/logo.svg'])
    assert_equal PRODUCT_WORKFLOWS, affected_product_workflows(['crates/puzzle/src/lib.rs'])
    assert_equal ['rust'], affected_product_workflows(['crates/puzzle/tests/new/fixture.json'])
    assert_equal PRODUCT_WORKFLOWS, affected_product_workflows(nil)
  end

  def test_paths_cover_changes_in_all_merges_since_the_previous_plan
    changes = ['apps/ios/Cubegin/CubeginApp.swift', 'apps/web/app/pages/index.vue']
    assert_equal %w[apple web], affected_product_workflows(changes)
    assert_empty affected_product_workflows([])
  end

  def test_checkpoint_advances_after_test_failure_but_skips_failed_plans
    runs = [
      { 'run_number' => 5, 'id' => 50, 'head_sha' => 'current', 'conclusion' => 'success' },
      { 'run_number' => 4, 'id' => 40, 'head_sha' => 'cancelled', 'conclusion' => 'cancelled' },
      { 'run_number' => 3, 'id' => 30, 'head_sha' => 'plan-failed', 'conclusion' => 'failure' },
      { 'run_number' => 2, 'id' => 20, 'head_sha' => 'tests-failed', 'conclusion' => 'failure' }
    ]
    assert_equal 'tests-failed', previous_planned_sha(runs, 5) { |run_id| run_id == 20 }
    assert_nil previous_planned_sha(runs, 5) { false }
  end
end
