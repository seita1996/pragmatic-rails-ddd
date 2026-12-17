module GenericProbe
  def self.failure(error)
    Dry::Monads::Result::Failure.new(error)
  end

  def self.lending_failure
    failure(:unavailable)
  end
end
