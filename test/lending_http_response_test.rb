require "minitest/autorun"
require_relative "../app/domain/lending/types"
require_relative "../app/domain/lending/results"
require_relative "../app/presenters/lending_http_response"
require_relative "../app/presenters/lending_http_response/response"

class LendingHttpResponseTest < Minitest::Test
  def test_every_known_error_preserves_payload_and_status
    {
      404 => %i[equipment_not_found borrower_not_found],
      422 => %i[invalid_period invalid_action invalid_input],
      403 => %i[not_loan_owner not_reservation_owner],
      409 => %i[unavailable not_on_loan not_in_maintenance overdue_loan reserved not_eligible]
    }.each do |status, errors|
      errors.each do |error|
        response = LendingHttpResponse.present(Lending::Results.failure(error))
        assert_equal status, response.status
        assert_equal({ error: error }, response.body)
      end
    end
  end

  def test_unknown_runtime_error_raises_rather_than_silently_becoming_an_http_error
    assert_raises(ArgumentError) do
      LendingHttpResponse.present(Lending::Results.failure(:unexpected_from_untyped_code))
    end
  end

  def test_success_is_a_value_without_rails
    types = Lending::Types
    event = types::Event.new(:returned, 10, 1, 100, nil)
    outcome = types::Outcome.new(types::Available.new(10), 2, event)
    response = LendingHttpResponse.present(Lending::Results.success(outcome))
    assert_equal 200, response.status
    assert_equal({ equipment_id: 10, event: :returned, borrower_id: 1, due_at: nil, reserved_for_id: 2 }, response.body)
    assert response.body.frozen?
  end
end
