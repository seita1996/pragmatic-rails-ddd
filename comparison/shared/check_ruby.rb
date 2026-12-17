require "csv"
require_relative "../../app/domain/lending/types"
require_relative "../../app/domain/lending/commands"
require_relative "../../app/domain/lending/results"
require_relative "../../app/domain/lending/operations"
require_relative "../../app/use_cases/lending_workflow"

types = Lending::Types
now = 1_800_000_000
cases = CSV.read(File.join(__dir__, "checkout.tsv"), headers: true, col_sep: "\t")
cases.each do |row|
  days = Integer(row.fetch("days"))
  reserved = row.fetch("reserved") == "-" ? nil : Integer(row.fetch("reserved"))
  borrower = types::Borrower.new(2, row.fetch("kind").to_sym)
  state = types::Available.new(1)
  snapshot = types::Snapshot.new(state, borrower, reserved, row.fetch("overdue") == "true")
  input = LendingWorkflow::Input.new(:checkout, state.id, borrower.id, days)
  result = LendingWorkflow.validate(input).bind do |command|
    Lending::Operations.decide(snapshot, command, now)
  end
  actual = result.success? ? "ok" : result.failure.to_s
  abort "#{row.fetch('case')}: expected #{row.fetch('expected')}, got #{actual}" unless actual == row.fetch("expected")
  next if result.failure?

  outcome = result.value!
  unless outcome.equipment == types::OnLoan.new(1, 2, now, now + days * 86_400) && outcome.reserved_for.nil?
    abort "#{row.fetch('case')}: incorrect success payload"
  end
end
puts "Ruby checkout: #{cases.size} shared cases passed"
