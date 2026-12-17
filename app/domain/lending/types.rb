module Lending
  module Types
    Available = Data.define(:id)
    OnLoan = Data.define(:id, :borrower_id, :checked_out_at, :due_at) do
      def initialize(id:, borrower_id:, checked_out_at:, due_at:)
        raise ArgumentError, "invalid loan identifiers" unless [id, borrower_id].all? { |value| value.is_a?(Integer) && value.positive? }
        raise ArgumentError, "invalid loan timestamps" unless checked_out_at.is_a?(Integer) && due_at.is_a?(Integer) && due_at > checked_out_at
        super
      end
    end
    Maintenance = Data.define(:id)
    Borrower = Data.define(:id, :kind) do
      def initialize(id:, kind:)
        raise ArgumentError, "invalid borrower" unless id.is_a?(Integer) && id.positive? && [:employee, :guest].include?(kind)
        super
      end
    end
    Snapshot = Data.define(:equipment, :borrower, :reserved_for, :overdue)
    Command = Data.define(:action, :equipment_id, :borrower_id, :days)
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
