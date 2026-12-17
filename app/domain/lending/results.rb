require "dry/monads"

module Lending
  module Results
    # A small, typed adapter over the real dry-monads constructors.
    def self.success(value)
      Dry::Monads::Result::Success.new(value)
    end

    def self.failure(error)
      Dry::Monads::Result::Failure.new(error)
    end
  end
end
