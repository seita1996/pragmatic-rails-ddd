require "minitest/autorun"
require_relative "../script/result_discard_lint"

class ResultDiscardLintTest < Minitest::Test
  def lines(source)
    ResultDiscardLint.inspect_source(source).map(&:first)
  end

  def test_real_steep_ignored_result_fixture
    path = File.expand_path("../experiments/typecheck/ignored_result.rb", __dir__)
    assert_equal [1], lines(File.read(path))
  end

  def test_non_tail_known_calls_in_branches_and_chains
    assert_equal [2, 4, 7], lines(<<~CODE)
      def work(command)
        LendingWorkflow.validate(command).bind { |value| value }
        if command
          ::Lending::Operations.decide(snapshot, command, now)
          :ok
        else
          Lending::Results.failure :invalid_action
          :error
        end
      end
    CODE
  end

  def test_consumed_or_returned_results_are_not_flagged
    assert_empty lines(<<~CODE)
      def work(command)
        result = LendingWorkflow.validate(command)
        present(Lending::Results.failure(:invalid_action), result)
        if result.failure?
          return Lending::Results.failure(:invalid_action)
        end
        Lending::Operations.decide(snapshot, command, now)
      end
    CODE
  end

  def test_no_claim_about_aliases_unused_assignments_or_discarded_block_tail
    assert_empty lines(<<~CODE)
      operations = Lending::Operations
      operations.decide(snapshot, command, now)
      unused = LendingWorkflow.validate(command)
      commands.each { |command| LendingWorkflow.validate(command) }
      :ok
    CODE
  end

  def test_parse_errors_are_not_silently_accepted
    assert_raises(SyntaxError) { lines("def broken(") }
  end
end
