require_relative "test_helper"
require "timeout"

class OutboxTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    LendingNotification.delete_all
    OutboxEvent.delete_all
    LendingEvent.delete_all
    EquipmentItem.delete_all
    Borrower.delete_all
    Category.delete_all
    Location.delete_all
    category = Category.create!(name: "Outbox")
    location = Location.create!(name: "Outbox")
    borrower = Borrower.create!(name: "Outbox", kind: "employee")
    @item = EquipmentItem.create!(name: "Outbox", category: category, location: location)
    @now = Time.at(1_800_000_000).utc
    workflow = LendingWorkflow.build(LendingGateway.new, -> { @now.to_i })
    assert workflow.call(Lending::Types::Command.new(:checkout, @item.id, borrower.id, 2)).success?
    @row = OutboxEvent.sole
    @publisher = WisperEventPublisher.new
    @publisher.subscribe(RecordLendingNotification.new)
    @clock = -> { @now }
  end

  test "delivery is deferred and the durable consumer is idempotent" do
    assert_equal 0, LendingNotification.count
    dispatcher = OutboxDispatcher.new(@publisher, clock: @clock)
    assert_equal({ published: 1, failed: 0 }, dispatcher.dispatch)
    assert_equal @now, @row.reload.published_at
    assert_equal 1, @row.attempts
    assert_equal @row.lending_event_id, LendingNotification.sole.lending_event_id
    assert_equal({ published: 0, failed: 0 }, dispatcher.dispatch)

    # Simulate a redelivery of the same stable ID (e.g. broker duplicate).
    @row.update!(published_at: nil)
    assert_equal({ published: 1, failed: 0 }, dispatcher.dispatch)
    assert_equal 1, LendingNotification.count
    assert_equal 2, @row.reload.attempts
  end

  test "partial publication failure retains stable ID, retries with backoff, and does not undo checkout" do
    deliveries = []
    should_fail = true
    publisher = Object.new
    notification_publisher = @publisher
    publisher.define_singleton_method(:publish) do |delivery|
      deliveries << delivery.event_id
      notification_publisher.publish(delivery)
      raise IOError, "simulated failure after subscriber" if should_fail
    end
    dispatcher = OutboxDispatcher.new(publisher, clock: @clock)
    assert_equal({ published: 0, failed: 1 }, dispatcher.dispatch)
    assert_equal "on_loan", @item.reload.state
    assert_equal 1, LendingEvent.count
    assert_nil @row.reload.published_at
    assert_equal 1, @row.attempts
    assert_equal "IOError", @row.last_error
    assert_equal @now + 2, @row.available_at
    assert_equal 0, LendingNotification.count, "database subscriber rolled back with savepoint"
    assert_equal({ published: 0, failed: 0 }, dispatcher.dispatch)
    should_fail = false
    @now += 2
    assert_equal({ published: 1, failed: 0 }, dispatcher.dispatch)
    assert_equal [@row.lending_event_id, @row.lending_event_id], deliveries
    assert_equal 1, LendingNotification.count
    assert_equal 2, @row.reload.attempts
    assert_nil @row.last_error
  end

  test "concurrent poller skips a locked row" do
    started = Queue.new
    release = Queue.new
    calls = Queue.new
    publisher = Object.new
    publisher.define_singleton_method(:publish) do |delivery|
      calls << delivery.event_id
      started << true
      release.pop
    end
    thread = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        OutboxDispatcher.new(publisher, clock: @clock).dispatch(limit: 1)
      end
    end
    begin
      Timeout.timeout(10) { started.pop }
      assert_equal({ published: 0, failed: 0 }, OutboxDispatcher.new(@publisher, clock: @clock).dispatch)
    ensure
      release << true
      Timeout.timeout(10) { thread.join }
    end
    assert_equal({ published: 1, failed: 0 }, thread.value)
    assert_equal 1, calls.size
    assert @row.reload.published_at
  end

  test "subscriber SQL errors roll back the savepoint without losing retry metadata" do
    publisher = Object.new
    publisher.define_singleton_method(:publish) do |delivery|
      LendingNotification.connection.execute("INSERT INTO lending_notifications (lending_event_id) VALUES (NULL)")
    end
    dispatcher = OutboxDispatcher.new(publisher, clock: @clock)
    assert_equal({ published: 0, failed: 1 }, dispatcher.dispatch)
    assert_nil @row.reload.published_at
    assert_equal 1, @row.attempts
    assert_equal "ActiveRecord::NotNullViolation", @row.last_error
  end

  test "subscriber rollback cannot be mistaken for successful delivery" do
    publisher = Object.new
    publisher.define_singleton_method(:publish) { |_| raise ActiveRecord::Rollback }
    dispatcher = OutboxDispatcher.new(publisher, clock: @clock)
    assert_equal({ published: 0, failed: 1 }, dispatcher.dispatch)
    assert_nil @row.reload.published_at
    assert_equal "OutboxDispatcher::DeliveryRolledBack", @row.last_error
  end

  test "cannot dispatch inside an uncommitted transaction" do
    OutboxEvent.transaction do
      assert_raises(ArgumentError) { OutboxDispatcher.new(@publisher, clock: @clock).dispatch }
    end
    assert_nil @row.reload.published_at
  end
end
