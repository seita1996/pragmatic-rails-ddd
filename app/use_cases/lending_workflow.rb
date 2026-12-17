module LendingWorkflow
  # Boundary input, not a domain command. Nil represents an absent or
  # unparseable HTTP attribute; actions are dispatch labels, not state types.
  Input = Data.define(:action, :equipment_id, :borrower_id, :days)

  # Composition is pure: neither clock nor gateway is called here.
  # Each invocation gets a new transaction and a current timestamp.
  def self.build(gateway, clock)
    ->(input) do
      validation = validate(input)
      case validation
      when Dry::Monads::Result::Success
        validation.bind do |accepted|
          gateway.execute(accepted, clock) do |snapshot, now|
            Lending::Operations.decide(snapshot, accepted, now)
          end
        end
      when Dry::Monads::Result::Failure
        validation
      else
        raise "Unexpected validation result"
      end
    end
  end

  # Parse the broad boundary record into a union of valid domain commands.
  # Business policies (e.g. guest maximum) still belong to the domain.
  def self.validate(input)
    equipment_id = input.equipment_id
    return Lending::Results.failure(:invalid_input) unless equipment_id && equipment_id.positive?

    borrower_id = input.borrower_id
    case input.action
    when :checkout, :extend
      return Lending::Results.failure(:invalid_input) unless borrower_id && borrower_id.positive?
      days = input.days
      return Lending::Results.failure(:invalid_input) unless days
      return Lending::Results.failure(:invalid_period) unless days.between?(1, 14)
      period = Lending::Types::LoanPeriod.new(days)
      if input.action == :checkout
        Lending::Results.success(Lending::Types::Checkout.new(equipment_id, borrower_id, period))
      else
        Lending::Results.success(Lending::Types::ExtendLoan.new(equipment_id, borrower_id, period))
      end
    when :reserve, :cancel_reservation
      return Lending::Results.failure(:invalid_input) unless borrower_id && borrower_id.positive?
      if input.action == :reserve
        Lending::Results.success(Lending::Types::Reserve.new(equipment_id, borrower_id))
      else
        Lending::Results.success(Lending::Types::CancelReservation.new(equipment_id, borrower_id))
      end
    when :return
      Lending::Results.success(Lending::Types::Return.new(equipment_id))
    when :start_maintenance
      Lending::Results.success(Lending::Types::StartMaintenance.new(equipment_id))
    when :finish_maintenance
      Lending::Results.success(Lending::Types::FinishMaintenance.new(equipment_id))
    else
      Lending::Results.failure(:invalid_action)
    end
  end
end
