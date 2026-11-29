require 'json'
require 'open3'
require 'yaml'

PRODUCT_WORKFLOWS = %w[apple web rust android].freeze

def read_command(*command)
  output, error, status = Open3.capture3(*command)
  raise "#{command.first} exited with #{status.exitstatus}: #{error}" unless status.success?

  output
end

def product_workflow_paths(workflow)
  yaml = YAML.safe_load(File.read(".github/workflows/#{workflow}.yml"), aliases: true)
  yaml.fetch('on') { yaml.fetch(true) }.fetch('push').fetch('paths')
end

def matches_ci_paths?(path, patterns)
  patterns.reduce(false) do |included, pattern|
    exclude = pattern.start_with?('!')
    glob = pattern.delete_prefix('!').sub(%r{/\*\*\z}, '/**/*')
    matches = File.fnmatch?(glob, path, File::FNM_PATHNAME | File::FNM_DOTMATCH)
    matches ? !exclude : included
  end
end

def affected_product_workflows(changes)
  return PRODUCT_WORKFLOWS if changes.nil?

  PRODUCT_WORKFLOWS.select do |workflow|
    patterns = product_workflow_paths(workflow)
    changes.any? { |path| matches_ci_paths?(path, patterns) }
  end
end

def previous_planned_sha(runs, run_number)
  runs.each do |run|
    next unless run.fetch('run_number') < run_number
    next unless %w[success failure].include?(run.fetch('conclusion'))

    return run.fetch('head_sha') if yield run.fetch('id')
  end
  nil
end

def run_daily_ci_plan
  actions = "repos/#{ENV.fetch('GITHUB_REPOSITORY')}/actions"
  sha = ENV.fetch('GITHUB_SHA')
  run_number = Integer(ENV.fetch('GITHUB_RUN_NUMBER'))
  runs_url = "#{actions}/workflows/daily.yml/runs?branch=main&event=schedule&status=completed&per_page=30"
  runs = JSON.parse(read_command('gh', 'api', runs_url)).fetch('workflow_runs')
  previous_sha = previous_planned_sha(runs, run_number) do |run_id|
    jobs = JSON.parse(read_command('gh', 'api', "#{actions}/runs/#{run_id}/jobs?per_page=100")).fetch('jobs')
    jobs.any? { |job| job['name'] == 'Plan daily CI' && job['conclusion'] == 'success' }
  end

  # Failed test runs still count as tested. A cancelled run or failed planner is
  # skipped when looking up the checkpoint so it cannot hide untested changes.
  changes = if previous_sha && system('git', 'merge-base', '--is-ancestor', previous_sha, sha)
              read_command('git', 'diff', '--name-only', '--no-renames', '-z', previous_sha, sha).split("\0")
            end
  workflows = affected_product_workflows(changes)
  puts "Daily CI #{previous_sha || '(first run)'} -> #{sha}"
  puts workflows.empty? ? 'No changed product workflows' : "Running: #{workflows.join(', ')}"
  File.open(ENV.fetch('GITHUB_OUTPUT'), 'a') do |output|
    PRODUCT_WORKFLOWS.each { |workflow| output.puts "#{workflow}=#{workflows.include?(workflow)}" }
  end
end

run_daily_ci_plan if $PROGRAM_NAME == __FILE__
