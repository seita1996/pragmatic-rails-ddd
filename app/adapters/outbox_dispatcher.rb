class OutboxDispatcher
  class DeliveryRolledBack < StandardError; end

  def initialize(publisher, clock: -> { Time.current })
    @publisher = publisher
    @clock = clock
  end

  # Bounded polling. Publish outside the command transaction. Each delivery has
  # its own transaction and a row lock, so competing pollers skip it.
  def dispatch(limit: 100)
    unless limit.is_a?(Integer) && limit.positive?
      raise ArgumentError, "limit must be a positive integer"
    end
    if OutboxEvent.connection.transaction_open?
      raise ArgumentError, "dispatch must run outside an existing transaction"
    end

    counts = { published: 0, failed: 0 }
    limit.times do
      status = dispatch_one
      break if status == :empty
      counts[status] += 1
    end
    counts
  end

  private

  def dispatch_one
    OutboxEvent.transaction do
      now = @clock.call
      row = OutboxEvent.where(published_at: nil).where("available_at <= ?", now)
        .order(:available_at, :id).lock("FOR UPDATE SKIP LOCKED").first
      next :empty unless row

      record = row.lending_event
      event = Lending::Types::Event.new(
        record.kind.to_sym, record.equipment_item_id, record.borrower_id,
        record.occurred_at, record.due_at
      )
      delivery = LendingDelivery.new(record.id, event)
      attempts = row.attempts + 1

      # Savepoint: a failing SQL subscriber can abort its own work without
      # aborting the transaction that records retry metadata. External effects
      # cannot be rolled back; consumers must handle duplicate deliveries.
      error = begin
        delivered = OutboxEvent.transaction(requires_new: true) do
          @publisher.publish(delivery)
          :delivered
        end
        # ActiveRecord::Rollback is swallowed by the transaction helper.
        raise DeliveryRolledBack unless delivered == :delivered
        nil
      rescue StandardError => exception
        exception
      end

      if error
        retry_at = @clock.call + [2**[attempts, 9].min, 300].min
        row.update!(attempts: attempts, available_at: retry_at, last_error: error.class.name)
        :failed
      else
        row.update!(attempts: attempts, published_at: @clock.call, last_error: nil)
        :published
      end
    end
  end
end
