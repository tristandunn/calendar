# frozen_string_literal: true

if ENV.fetch("CI", ENV.fetch("COVERAGE", false))
  require "simplecov"
  require "simplecov-console"

  SimpleCov.formatter = SimpleCov::Formatter::Console
  SimpleCov.start do
    coverage_dir "./tmp/coverage"
    enable_coverage :branch
    minimum_coverage line: 100, branch: 100
    cover "lib/**/*.rb"
  end
end

require "digest"
require "fileutils"
require "open-uri"
require "socket"
require "tmpdir"
require "yaml"

require "active_support/core_ext/date"
require "active_support/core_ext/time/calculations"
require "icalendar"
require "icalendar/recurrence"

%w(config month text subscriptions settings feed events lanes).each { |name| require_relative "../lib/#{name}" }

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |file| require file }

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    # Enforce expect syntax.
    expectations.syntax = :expect

    # Include chained clauses in the descriptions of custom matchers.
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    # Prevent mocking or stubbing a method that does not exist on a real object.
    mocks.verify_partial_doubles = true
  end

  # Inherit shared context metadata in host groups and examples.
  config.shared_context_metadata_behavior = :apply_to_host_groups

  # Run specs in random order to surface order dependencies.
  config.order = :random

  # Seed global randomization so a failure can be reproduced with --seed.
  Kernel.srand config.seed

  # Raise errors for any deprecations.
  config.raise_errors_for_deprecations!
end
