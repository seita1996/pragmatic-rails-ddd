# Isolated ActiveRecord model; verified against a real temporary PostgreSQL table.
class ChangeRailsEquipment < ActiveRecord::Base
  self.table_name = "change_experiment_equipment"
  enum :state, {
    available: "available", on_loan: "on_loan", maintenance: "maintenance",
    # NEW_STATE
  }

  def checkout!
    return false unless available?
    update!(state: :on_loan)
    true
  end

  def label
    case state
    when "available" then "available"
    when "on_loan" then "on_loan"
    when "maintenance" then "maintenance"
    # NEW_LABEL
    end
  end
end
