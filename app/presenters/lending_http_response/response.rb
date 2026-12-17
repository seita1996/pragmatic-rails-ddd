module LendingHttpResponse
  Response = Data.define(:status, :body) do
    def initialize(status:, body:)
      raise ArgumentError, "Unmapped lending response" unless status.is_a?(Integer)
      super(status: status, body: body.freeze)
    end
  end
end
