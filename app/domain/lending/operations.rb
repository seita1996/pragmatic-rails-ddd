module Lending
  module Operations
    DAY = 86_400

    # All times are UTC epoch seconds. Inputs are already-loaded domain values.
    # No database, clock, Rails, event publication, or mutation here.
    def self.decide(snapshot, command, now)
      state = snapshot.equipment
      borrower = snapshot.borrower
      reserved_for = snapshot.reserved_for

      case command.action
      when :checkout
        return Results.failure(:unavailable) unless state.is_a?(Types::Available)
        return Results.failure(:borrower_not_found) unless borrower
        days = command.days
        return Results.failure(:invalid_period) unless days && days.between?(1, 14)
        checkout(state, borrower, Types::LoanPeriod.new(days), reserved_for, snapshot.overdue, now)
      when :return
        return Results.failure(:not_on_loan) unless state.is_a?(Types::OnLoan)
        Results.success(return_equipment(state, reserved_for, now))
      when :extend
        return Results.failure(:not_on_loan) unless state.is_a?(Types::OnLoan)
        return Results.failure(:borrower_not_found) unless borrower
        days = command.days
        return Results.failure(:invalid_period) unless days && days.between?(1, 14)
        extend_loan(state, borrower, Types::LoanPeriod.new(days), reserved_for, now)
      when :reserve
        return Results.failure(:not_on_loan) unless state.is_a?(Types::OnLoan)
        return Results.failure(:borrower_not_found) unless borrower
        reserve(state, borrower, reserved_for, now)
      when :cancel_reservation
        return Results.failure(:borrower_not_found) unless borrower
        return Results.failure(:not_reservation_owner) unless reserved_for == borrower.id
        Results.success(outcome(state, nil, :reservation_cancelled, borrower.id, now))
      when :start_maintenance
        return Results.failure(:unavailable) unless state.is_a?(Types::Available)
        return Results.failure(:reserved) if reserved_for
        Results.success(outcome(Types::Maintenance.new(state.id), nil, :maintenance_started, nil, now))
      when :finish_maintenance
        return Results.failure(:not_in_maintenance) unless state.is_a?(Types::Maintenance)
        Results.success(outcome(Types::Available.new(state.id), nil, :maintenance_finished, nil, now))
      else
        Results.failure(:invalid_action)
      end
    end

    def self.checkout(state, borrower, period, reserved_for, overdue, now)
      return Results.failure(:overdue_loan) if overdue
      return Results.failure(:reserved) if reserved_for && reserved_for != borrower.id
      return Results.failure(:invalid_period) if period.days > max_days(borrower)
      next_state = Types::OnLoan.new(state.id, borrower.id, now, now + period.days * DAY)
      Results.success(outcome(next_state, nil, :checked_out, borrower.id, now))
    end

    # This function is total for an OnLoan state: the caller has already narrowed.
    def self.return_equipment(state, reserved_for, now)
      outcome(Types::Available.new(state.id), reserved_for, :returned, state.borrower_id, now)
    end

    # days means total duration from checkout, not additional days.
    def self.extend_loan(state, borrower, period, reserved_for, now)
      return Results.failure(:not_loan_owner) unless borrower.id == state.borrower_id
      return Results.failure(:overdue_loan) if state.due_at <= now
      return Results.failure(:reserved) if reserved_for
      return Results.failure(:invalid_period) if period.days > max_days(borrower)
      due_at = state.checked_out_at + period.days * DAY
      return Results.failure(:invalid_period) if due_at <= state.due_at
      next_state = Types::OnLoan.new(state.id, state.borrower_id, state.checked_out_at, due_at)
      Results.success(outcome(next_state, reserved_for, :extended, borrower.id, now))
    end

    def self.reserve(state, borrower, reserved_for, now)
      return Results.failure(:reserved) if reserved_for
      return Results.failure(:not_eligible) if borrower.id == state.borrower_id
      Results.success(outcome(state, borrower.id, :reserved, borrower.id, now))
    end

    def self.max_days(borrower)
      borrower.kind == :employee ? 14 : 3
    end

    def self.outcome(state, reserved_for, kind, borrower_id, now)
      due_at = state.is_a?(Types::OnLoan) ? state.due_at : nil
      Types::Outcome.new(state, reserved_for, Types::Event.new(kind, state.id, borrower_id, now, due_at))
    end
  end
end
