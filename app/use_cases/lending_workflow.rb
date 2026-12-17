module LendingWorkflow
  # Composition is pure: neither clock nor gateway is called here.
  # Each invocation gets a new transaction and a current timestamp.
  def self.build(gateway, clock)
    ->(command) do
      validation = validate(command)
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

  # Application-level input checks before acquiring DB locks.
  # The domain separately enforces the business rule (e.g. guest maximum).
  def self.validate(command)
    if command.action == :checkout || command.action == :extend
      days = command.days
      return Lending::Results.failure(:invalid_period) unless days && days.between?(1, 14)
    end
    Lending::Results.success(command)
  end
end
