module Lending
  module Commands
    def self.borrower_id(command)
      case command
      when Types::Checkout, Types::ExtendLoan, Types::Reserve, Types::CancelReservation
        command.borrower_id
      when Types::Return, Types::StartMaintenance, Types::FinishMaintenance
        nil
      else
        raise ArgumentError, "unexpected validated command"
      end
    end
  end
end
