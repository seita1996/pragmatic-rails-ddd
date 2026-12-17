require_relative "test_helper"

class ApiTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    LendingNotification.delete_all
    OutboxEvent.delete_all
    LendingEvent.delete_all
    EquipmentItem.delete_all
    Borrower.delete_all
    Category.delete_all
    Location.delete_all
    @category = Category.create!(name: "Camera")
    @location = Location.create!(name: "Shelf")
    @employee = Borrower.create!(name: "Employee", kind: "employee")
    @guest = Borrower.create!(name: "Guest", kind: "guest")
    @item = EquipmentItem.create!(name: "Camera 1", category: @category, location: @location)
  end

  def event_path(action)
    "/equipment_items/#{@item.id}/#{action}"
  end

  test "ordinary catalog CRUD and strong parameter boundaries" do
    post "/categories", params: { category: { name: "Audio" } }, as: :json
    assert_response :created
    category = JSON.parse(response.body)
    patch "/categories/#{category.fetch('id')}", params: { category: { name: "Sound" } }, as: :json
    assert_response :success
    delete "/categories/#{category.fetch('id')}"
    assert_response :no_content
    patch "/equipment_items/#{@item.id}", params: { equipment_item: { name: "Camera 2", state: "on_loan", borrower_id: @employee.id } }, as: :json
    assert_response :success
    assert_equal "available", @item.reload.state
    assert_nil @item.borrower_id
  end

  test "malformed raw input never reaches the lending gateway" do
    post event_path("checkout"), params: { borrower_id: @employee.id }, as: :json
    assert_response :unprocessable_entity
    assert_equal "invalid_input", JSON.parse(response.body).fetch("error")
    post event_path("checkout"), params: { borrower_id: @employee.id, days: 15 }, as: :json
    assert_response :unprocessable_entity
    assert_equal "invalid_period", JSON.parse(response.body).fetch("error")
    assert_equal 0, LendingEvent.count
    assert_equal 0, OutboxEvent.count
    assert_equal "available", @item.reload.state
  end

  test "checkout failure does not write state or audit event" do
    post event_path("checkout"), params: { borrower_id: @guest.id, days: 5 }, as: :json
    assert_response :unprocessable_entity
    assert_equal "invalid_period", JSON.parse(response.body).fetch("error")
    assert_equal "available", @item.reload.state
    assert_equal 0, LendingEvent.count
    assert_equal 0, OutboxEvent.count
  end

  test "checkout reserve return and next borrower" do
    post event_path("checkout"), params: { borrower_id: @employee.id, days: 7 }, as: :json
    assert_response :success
    assert_equal "on_loan", @item.reload.state
    post event_path("checkout"), params: { borrower_id: @guest.id, days: 2 }, as: :json
    assert_response :conflict
    post event_path("reserve"), params: { borrower_id: @guest.id }, as: :json
    assert_response :success
    post event_path("extend"), params: { borrower_id: @employee.id, days: 10 }, as: :json
    assert_response :conflict
    delete "/equipment_items/#{@item.id}"
    assert_response :conflict
    post event_path("return"), as: :json
    assert_response :success
    post event_path("checkout"), params: { borrower_id: @guest.id, days: 2 }, as: :json
    assert_response :success
    assert_equal @guest.id, @item.reload.borrower_id
    assert_nil @item.reserved_for_id
    assert_equal %w[checked_out reserved returned checked_out], LendingEvent.order(:id).pluck(:kind)
    assert_equal 4, OutboxEvent.count
    assert_equal 0, LendingNotification.count
  end

  test "reservation cancellation allows a valid extension" do
    post event_path("checkout"), params: { borrower_id: @employee.id, days: 2 }, as: :json
    assert_response :success
    original_due = @item.reload.due_at
    post event_path("reserve"), params: { borrower_id: @guest.id }, as: :json
    assert_response :success
    post event_path("cancel_reservation"), params: { borrower_id: @employee.id }, as: :json
    assert_response :forbidden
    post event_path("cancel_reservation"), params: { borrower_id: @guest.id }, as: :json
    assert_response :success
    post event_path("extend"), params: { borrower_id: @employee.id, days: 5 }, as: :json
    assert_response :success
    assert_equal original_due + 3 * 86_400, @item.reload.due_at
  end

  test "an overdue loan blocks another checkout" do
    # Simulate a previously issued loan whose clock has passed the deadline.
    previous = EquipmentItem.create!(name: "Old loan", category: @category, location: @location,
      state: "on_loan", borrower_id: @employee.id, checked_out_at: Time.current.to_i - 172_800, due_at: Time.current.to_i - 86_400)
    post event_path("checkout"), params: { borrower_id: @employee.id, days: 2 }, as: :json
    assert_response :conflict
    assert_equal "overdue_loan", JSON.parse(response.body).fetch("error")
    assert_equal "on_loan", previous.reload.state
    assert_equal "available", @item.reload.state
    assert_equal 0, LendingEvent.count
    assert_equal 0, OutboxEvent.count
  end

  test "maintenance blocks checkout" do
    post event_path("start_maintenance"), as: :json
    assert_response :success
    post event_path("checkout"), params: { borrower_id: @employee.id, days: 1 }, as: :json
    assert_response :conflict
    post event_path("finish_maintenance"), as: :json
    assert_response :success
    assert_equal "available", @item.reload.state
  end

  test "concurrent checkout serializes and enqueues only committed success" do
    events = Queue.new
    publisher = Object.new
    publisher.define_singleton_method(:publish) { |event| events << event }
    gateway = LendingGateway.new
    ready = Queue.new
    start = Queue.new
    threads = [@employee.id, @guest.id].map do |person_id|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          command = LendingWorkflow::Input.new(:checkout, @item.id, person_id, 2)
          LendingWorkflow.build(gateway, -> { 1_800_000_000 }).call(command)
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    results = threads.map(&:value)
    assert_equal 1, results.count(&:success?)
    assert_equal [:unavailable], results.select(&:failure?).map(&:failure)
    assert_equal 1, LendingEvent.count
    assert_equal 1, OutboxEvent.count
    assert_empty events
    dispatcher = OutboxDispatcher.new(publisher, clock: -> { Time.at(1_800_000_000).utc })
    assert_equal({ published: 1, failed: 0 }, dispatcher.dispatch)
    assert_equal LendingEvent.sole.id, events.pop.event_id
  end
end
