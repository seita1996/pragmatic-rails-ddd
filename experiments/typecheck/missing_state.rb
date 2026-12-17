module Probe
  def self.label(state)
    case state
    when Lending::Types::Available then "available"
    when Lending::Types::OnLoan then "on loan"
    when Lending::Types::Maintenance then "maintenance"
    end
  end
end
