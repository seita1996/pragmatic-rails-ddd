require "minitest/autorun"
require_relative "../app/domain/lending/types"
require_relative "../app/domain/lending/results"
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
    O.decide(T::Snapshot.new(state, borrower, reserved, overdue), T::Command.new(action, state.id, borrower&.id, days), now)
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
    invalid = T::Command.new(:checkout, 10, 1, 0)
    assert_equal :invalid_period, run.call(invalid).failure
    assert_equal [0, 0], [reads, ticks]
    command = T::Command.new(:checkout, 10, 1, 2)
    assert_equal NOW + 1, run.call(command).value!.event.at
    assert_equal NOW + 2, run.call(command).value!.event.at
    assert_equal [2, 2], [reads, ticks]
  end
end
