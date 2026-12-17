class LendingController < ApplicationController
  def checkout = execute(:checkout, borrower_required: true, days_required: true)
  def return_item = execute(:return)
  def extend_loan = execute(:extend, borrower_required: true, days_required: true)
  def reserve = execute(:reserve, borrower_required: true)
  def cancel_reservation = execute(:cancel_reservation, borrower_required: true)
  def start_maintenance = execute(:start_maintenance)
  def finish_maintenance = execute(:finish_maintenance)

  private

  def execute(action, borrower_required: false, days_required: false)
    equipment_id = positive_integer(params[:id])
    borrower_id = positive_integer(params[:borrower_id]) if borrower_required
    days = positive_integer(params[:days]) if days_required
    unless equipment_id && (!borrower_required || borrower_id) && (!days_required || days)
      return render json: { error: "invalid_input" }, status: :unprocessable_entity
    end

    command = Lending::Types::Command.new(action, equipment_id, borrower_id, days)
    publisher = WisperEventPublisher.new
    publisher.subscribe(LogLendingEvents.new)
    workflow = LendingWorkflow.build(LendingGateway.new(publisher), -> { Time.current.to_i })
    result = workflow.call(command)
    present(result)
  end

  def present(result)
    case result
    when Dry::Monads::Result::Success
      outcome = result.value!
      event = outcome.event
      render json: {
        equipment_id: outcome.equipment.id,
        event: event.kind,
        borrower_id: event.borrower_id,
        due_at: event.due_at,
        reserved_for_id: outcome.reserved_for
      }
    when Dry::Monads::Result::Failure
      error = result.failure
      status = case error
      when :equipment_not_found, :borrower_not_found then :not_found
      when :invalid_period, :invalid_action then :unprocessable_entity
      when :not_loan_owner, :not_reservation_owner then :forbidden
      when :unavailable, :not_on_loan, :not_in_maintenance, :overdue_loan, :reserved, :not_eligible then :conflict
      else raise "Unmapped lending error: #{error.inspect}"
      end
      render json: { error: error }, status: status
    else
      raise "Unexpected lending result"
    end
  end

  def positive_integer(value)
    case value
    when Integer then value if value.positive?
    when String then value.to_i if /\A[1-9]\d*\z/.match?(value)
    end
  end
end
