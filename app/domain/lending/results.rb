require "dry/monads"

module Lending
  module Results
    # A small, typed adapter over the real dry-monads constructors.
    def self.success(value)
      Dry::Monads::Result::Success.new(value)
    end

    # Preserve the closed lending error union in RBS. A generic factory
    # inferred Failure[Symbol] for literals in Steep (see the experiment).
    def self.failure(error)
      Dry::Monads::Result::Failure.new(error)
    end
  end
end
