class LendingEventsController < ApplicationController
  def index
    render json: LendingEvent.order(:id)
  end
end
