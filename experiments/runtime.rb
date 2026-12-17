# Each line reports an observed property; these counterexamples are intentional.
require_relative "../app/domain/lending/types"
require_relative "../app/domain/lending/results"
require_relative "../app/domain/lending/operations"
require_relative "../app/use_cases/lending_workflow"
require "json"

T = Lending::Types
R = Lending::Results
observations = {}

accessories = Data.define(:items).new(["charger"])
accessories.items << "cable"
observations[:shallow_immutability] = accessories.items == ["charger", "cable"]

# Data enforces no domain invariants by itself. The public LoanPeriod constructor does.
invalid = Data.define(:id, :borrower_id, :checked_out_at, :due_at).new(1, 2, 100, 99)
observations[:raw_data_can_violate_invariant] = invalid.due_at < invalid.checked_out_at
observations[:smart_constructor_rejects_negative] = begin
  T::LoanPeriod.new(-1)
  false
rescue ArgumentError
  true
end

observations[:validated_data_constructor_rejects_bad_state] = begin
  T::OnLoan.new(1, 2, 100, 99)
  false
rescue ArgumentError
  true
end
observations[:validated_data_with_rejects_bad_state] = begin
  T::OnLoan.new(1, 2, 100, 101).with(due_at: 99)
  false
rescue ArgumentError
  true
end

failure = R.failure(:invalid_period)
observations[:failure_is_truthy] = !!failure
observations[:unsafe_unwrap_raises] = begin
  failure.value!
  false
rescue Dry::Monads::UnwrapError
  true
end

calls = 0
operation = ->(policy, days) { calls += 1; days <= policy }
employee = operation.curry.call(14)
observations[:partial_application_defers_body] = calls.zero?
employee.call(3)
employee.call(1)
observations[:repeated_call_reexecutes_body] = calls == 2

effects = 0
failed = R.failure(:invalid_period).bind { |_value| effects += 1; R.success(:saved) }
observations[:bind_short_circuits] = failed.failure? && effects.zero?

# A signature cannot show that this function has a side effect.
external = 0
mutating = ->(value) { external += 1; value }
mutating.call(7)
mutating.call(7)
observations[:same_return_type_can_hide_effect] = external == 2

puts JSON.pretty_generate(observations)
abort "Unexpected runtime behavior" unless observations.values.all?
