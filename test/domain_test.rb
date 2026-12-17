require "minitest/autorun"
require_relative "../app/domain/lending/types"
require_relative "../app/domain/lending/results"
require_relative "../app/domain/lending/commands"
require_relative "../app/domain/lending/operations"
require_relative "../app/use_cases/lending_workflow"

class DomainTest < Minitest::Test
  T = Lending::Types
  O = Lending::Operations
  NOW = 1_800_000_000
  EMPLOYEE = T::Borrower.new(1, :employee)
  GUEST = T::Borrower.new(2, :guest)
  AVAILABLE = T::Available.new(10)

  def decide(action, state: AVAILABLE, borrower: EMPLOYEE, days: nil, reserved: nil, overdue: false, now: NOW)
    validation = LendingWorkflow.validate(LendingWorkflow::Input.new(action, state.id, borrower&.id, days))
    return validation if validation.failure?
    command = validation.value!
    person = Lending::Commands.borrower_id(command) && borrower
    O.decide(T::Snapshot.new(state, person, reserved, overdue), command, now)
  end

  def test_checkout_creates_new_state_and_event_without_mutating_input
    outcome = decide(:checkout, days: 14).value!
    assert_equal T::OnLoan.new(10, 1, NOW, NOW + 14 * O::DAY), outcome.equipment
    assert_equal :checked_out, outcome.event.kind
    assert_equal AVAILABLE, T::Available.new(10)
  end

  def test_business_failures
    assert_equal :invalid_period, decide(:checkout, days: 15).failure
    assert_equal :invalid_period, decide(:checkout, borrower: GUEST, days: 4).failure
    assert_equal :overdue_loan, decide(:checkout, days: 1, overdue: true).failure
    assert_equal :reserved, decide(:checkout, days: 1, reserved: GUEST.id).failure
    assert_equal :unavailable, decide(:checkout, days: 1, state: T::Maintenance.new(10)).failure
    assert_raises(ArgumentError) { T::LoanPeriod.new(-1) }
  end

  def test_reservation_return_and_checkout
    loan = decide(:checkout, days: 7).value!.equipment
    assert_equal :not_eligible, decide(:reserve, state: loan).failure
    reserved = decide(:reserve, state: loan, borrower: GUEST).value!
    assert_equal GUEST.id, reserved.reserved_for
    assert_equal :reserved, decide(:extend, state: loan, reserved: GUEST.id, days: 10).failure
    returned = decide(:return, state: loan, reserved: GUEST.id).value!
    assert_instance_of T::Available, returned.equipment
    next_loan = decide(:checkout, state: returned.equipment, borrower: GUEST, reserved: returned.reserved_for, days: 3).value!
    assert_nil next_loan.reserved_for
    assert_equal GUEST.id, next_loan.equipment.borrower_id
  end

  def test_extend_and_maintenance
    loan = decide(:checkout, days: 7).value!.equipment
    assert_equal :not_loan_owner, decide(:extend, state: loan, borrower: GUEST, days: 10).failure
    assert_equal :invalid_period, decide(:extend, state: loan, days: 6).failure
    assert_equal :overdue_loan, decide(:extend, state: loan, days: 10, now: loan.due_at).failure
    assert_equal NOW + 10 * O::DAY, decide(:extend, state: loan, days: 10).value!.equipment.due_at
    assert_equal :reserved, decide(:start_maintenance, reserved: GUEST.id).failure
    maintenance = decide(:start_maintenance).value!.equipment
    assert_instance_of T::Maintenance, maintenance
    assert_instance_of T::Available, decide(:finish_maintenance, state: maintenance).value!.equipment
  end

  # Deterministic generated cases: not a proof, and not a substitute for DB tests.
  def test_generated_periods_obey_policy
    random = Random.new(20261217)
    300.times do
      person = random.rand(2).zero? ? EMPLOYEE : GUEST
      days = random.rand(-10..25)
      result = decide(:checkout, borrower: person, days: days)
      expected = days.between?(1, person.kind == :guest ? 3 : 14)
      assert_equal expected, result.success?, "kind=#{person.kind}, days=#{days}"
      assert_equal NOW + days * O::DAY, result.value!.equipment.due_at if expected
    end
  end

  # Exercise long, reachable histories, not just independent day values.
  # The predicates below cover invariants rather than duplicate all branch logic.
  def test_generated_reachable_histories_preserve_invariants
    random = Random.new(20261218)
    actions = %i[checkout return extend reserve cancel_reservation start_maintenance finish_maintenance]
    successes = 0
    failures = 0
    12.times do
      state = AVAILABLE
      reserved = nil
      now = NOW
      80.times do
        action = actions.sample(random: random)
        borrower = [EMPLOYEE, GUEST].sample(random: random)
        input = LendingWorkflow::Input.new(action, state.id, borrower.id, random.rand(1..16))
        validation = LendingWorkflow.validate(input)
        if validation.failure?
          failures += 1
          next
        end
        command = validation.value!
        person = Lending::Commands.borrower_id(command) && borrower
        snapshot = T::Snapshot.new(state, person, reserved, false)
        previous = [snapshot.equipment.to_h, snapshot.reserved_for]
        result = O.decide(snapshot, command, now)
        assert_equal previous, [snapshot.equipment.to_h, snapshot.reserved_for], "input mutated"
        if result.success?
          successes += 1
          outcome = result.value!
          assert_equal state.id, outcome.equipment.id
          assert_equal state.id, outcome.event.equipment_id
          assert_equal now, outcome.event.at
          state, reserved = outcome.equipment, outcome.reserved_for
          if state.is_a?(T::OnLoan)
            assert_operator state.due_at, :>, state.checked_out_at
            assert_equal state.due_at, outcome.event.due_at
            refute_equal state.borrower_id, reserved
          else
            assert_nil outcome.event.due_at
            assert_nil reserved if state.is_a?(T::Maintenance)
          end
        else
          failures += 1
          assert_includes %i[unavailable not_on_loan not_in_maintenance invalid_period overdue_loan reserved not_loan_owner not_reservation_owner not_eligible], result.failure
        end
        now += random.rand(0..86_400)
      end
    end
    assert_operator successes, :>, 0
    assert_operator failures, :>, 0
  end

  def test_validate_raw_input_into_specific_command_shapes
    raw = LendingWorkflow::Input
    checkout = LendingWorkflow.validate(raw.new(:checkout, 10, 1, 3)).value!
    assert_instance_of T::Checkout, checkout
    assert_equal 3, checkout.period.days
    assert_equal 1, checkout.borrower_id
    returned = LendingWorkflow.validate(raw.new(:return, 10, 1, 3)).value!
    assert_instance_of T::Return, returned
    assert_nil Lending::Commands.borrower_id(returned)
    refute_respond_to returned, :period
    refute_respond_to returned, :borrower_id
    assert_equal :invalid_input, LendingWorkflow.validate(raw.new(:checkout, 10, nil, 3)).failure
    assert_equal :invalid_input, LendingWorkflow.validate(raw.new(:checkout, 10, 1, nil)).failure
    assert_equal :invalid_input, LendingWorkflow.validate(raw.new(:return, nil, nil, nil)).failure
    assert_equal :invalid_action, LendingWorkflow.validate(raw.new(:unknown, 10, nil, nil)).failure
    assert_raises(ArgumentError) { T::Checkout.new(10, 1, nil) }
    assert_raises(ArgumentError) { T::Checkout.new(10, nil, T::LoanPeriod.new(3)) }
    assert_raises(ArgumentError) { checkout.with(period: nil) }
    assert_raises(ArgumentError) { T::Return.new(0) }
  end

  def test_mismatched_snapshot_is_an_adapter_defect
    command = T::Checkout.new(10, EMPLOYEE.id, T::LoanPeriod.new(3))
    assert_raises(ArgumentError) do
      O.decide(T::Snapshot.new(T::Available.new(99), EMPLOYEE, nil, false), command, NOW)
    end
    assert_raises(ArgumentError) do
      O.decide(T::Snapshot.new(AVAILABLE, GUEST, nil, false), command, NOW)
    end
  end

  def test_workflow_construction_is_deferred_and_clock_runs_per_invocation
    reads = 0
    ticks = 0
    gateway = Object.new
    gateway.define_singleton_method(:execute) do |_command, clock, &decision|
      reads += 1
      decision.call(T::Snapshot.new(AVAILABLE, EMPLOYEE, nil, false), clock.call)
    end
    run = LendingWorkflow.build(gateway, -> { ticks += 1; NOW + ticks })
    assert_equal [0, 0], [reads, ticks]
    invalid = LendingWorkflow::Input.new(:checkout, 10, 1, 0)
    assert_equal :invalid_period, run.call(invalid).failure
    assert_equal [0, 0], [reads, ticks]
    command = LendingWorkflow::Input.new(:checkout, 10, 1, 2)
    assert_equal NOW + 1, run.call(command).value!.event.at
    assert_equal NOW + 2, run.call(command).value!.event.at
    assert_equal [2, 2], [reads, ticks]
  end
end
