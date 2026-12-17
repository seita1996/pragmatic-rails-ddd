class LendingController < ApplicationController
  def checkout = execute(:checkout)
  def return_item = execute(:return)
  def extend_loan = execute(:extend)
  def reserve = execute(:reserve)
  def cancel_reservation = execute(:cancel_reservation)
  def start_maintenance = execute(:start_maintenance)
  def finish_maintenance = execute(:finish_maintenance)

  private

  def execute(action)
    input = LendingWorkflow::Input.new(
      action, positive_integer(params[:id]), positive_integer(params[:borrower_id]), positive_integer(params[:days])
    )
    workflow = LendingWorkflow.build(LendingGateway.new, -> { Time.current.to_i })
    response = LendingHttpResponse.present(workflow.call(input))
    render json: response.body, status: response.status
  end

  def positive_integer(value)
    case value
    when Integer then value if value.positive?
    when String then value.to_i if /\A[1-9]\d*\z/.match?(value)
    end
  end
end
