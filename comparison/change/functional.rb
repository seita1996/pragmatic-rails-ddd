module ChangeFunctional
  def self.checkout(state)
    if state.is_a?(Available)
      [true, OnLoan.new(state.id)]
    else
      [false, state]
    end
  end

  def self.label(state)
    case state
    when Available then "available"
    when OnLoan then "on_loan"
    when Maintenance then "maintenance"
    # NEW_LABEL
    end
  end
end
