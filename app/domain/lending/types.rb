module Lending
  module Types
    def self.require_id!(value)
      raise ArgumentError, "positive ID required" unless value.is_a?(Integer) && value.positive?
    end

    Available = Data.define(:id) do
      def initialize(id:)
        Types.require_id!(id)
        super
      end
    end
    OnLoan = Data.define(:id, :borrower_id, :checked_out_at, :due_at) do
      def initialize(id:, borrower_id:, checked_out_at:, due_at:)
        raise ArgumentError, "invalid loan identifiers" unless [id, borrower_id].all? { |value| value.is_a?(Integer) && value.positive? }
        raise ArgumentError, "invalid loan timestamps" unless checked_out_at.is_a?(Integer) && due_at.is_a?(Integer) && due_at > checked_out_at
        super
      end
    end
    Maintenance = Data.define(:id) do
      def initialize(id:)
        Types.require_id!(id)
        super
      end
    end
    Borrower = Data.define(:id, :kind) do
      def initialize(id:, kind:)
        raise ArgumentError, "invalid borrower" unless id.is_a?(Integer) && id.positive? && [:employee, :guest].include?(kind)
        super
      end
    end
    Snapshot = Data.define(:equipment, :borrower, :reserved_for, :overdue)
    # Validated commands: no nil period, no borrower on staff-only actions.
    Checkout = Data.define(:equipment_id, :borrower_id, :period) do
      def initialize(equipment_id:, borrower_id:, period:)
        Types.require_id!(equipment_id)
        Types.require_id!(borrower_id)
        raise ArgumentError, "LoanPeriod required" unless period.is_a?(LoanPeriod)
        super
      end
    end
    ExtendLoan = Data.define(:equipment_id, :borrower_id, :period) do
      def initialize(equipment_id:, borrower_id:, period:)
        Types.require_id!(equipment_id)
        Types.require_id!(borrower_id)
        raise ArgumentError, "LoanPeriod required" unless period.is_a?(LoanPeriod)
        super
      end
    end
    Reserve = Data.define(:equipment_id, :borrower_id) do
      def initialize(equipment_id:, borrower_id:)
        Types.require_id!(equipment_id)
        Types.require_id!(borrower_id)
        super
      end
    end
    CancelReservation = Data.define(:equipment_id, :borrower_id) do
      def initialize(equipment_id:, borrower_id:)
        Types.require_id!(equipment_id)
        Types.require_id!(borrower_id)
        super
      end
    end
    Return = Data.define(:equipment_id) do
      def initialize(equipment_id:)
        Types.require_id!(equipment_id)
        super
      end
    end
    StartMaintenance = Data.define(:equipment_id) do
      def initialize(equipment_id:)
        Types.require_id!(equipment_id)
        super
      end
    end
    FinishMaintenance = Data.define(:equipment_id) do
      def initialize(equipment_id:)
        Types.require_id!(equipment_id)
        super
      end
    end
    Event = Data.define(:kind, :equipment_id, :borrower_id, :at, :due_at)
    Outcome = Data.define(:equipment, :reserved_for, :event)

    class LoanPeriod
      attr_reader :days

      def initialize(days)
        unless days.is_a?(Integer) && days.between?(1, 14)
          raise ArgumentError, "loan period must be an integer from 1 to 14"
        end
        @days = days
        freeze
      end
    end
  end
end
