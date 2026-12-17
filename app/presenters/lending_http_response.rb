# Pure HTTP-edge translation. Rails renders the returned value; the domain and
# use case know nothing about statuses or JSON.
module LendingHttpResponse
  def self.present(result)
    case result
    when Dry::Monads::Result::Success
      outcome = result.value!
      event = outcome.event
      Response.new(200, {
        equipment_id: outcome.equipment.id,
        event: event.kind,
        borrower_id: event.borrower_id,
        due_at: event.due_at,
        reserved_for_id: outcome.reserved_for
      })
    when Dry::Monads::Result::Failure
      error = result.failure
      Response.new(error_status(error), { error: error })
    else
      raise "Unexpected lending result"
    end
  end

  # Deliberately no fallback: the closed RBS symbol union must return Integer
  # for every member. The Response constructor rejects nil at runtime if
  # untyped code bypasses that contract.
  def self.error_status(error)
    case error
    when :equipment_not_found, :borrower_not_found then 404
    when :invalid_period, :invalid_action, :invalid_input then 422
    when :not_loan_owner, :not_reservation_owner then 403
    when :unavailable, :not_on_loan, :not_in_maintenance, :overdue_loan, :reserved, :not_eligible then 409
    end
  end
end
