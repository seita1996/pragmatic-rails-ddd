class RecordLendingNotification
  def lending_event(delivery)
    # The unique index, not a find-then-insert check, enforces idempotency.
    LendingNotification.create_or_find_by!(lending_event_id: delivery.event_id)
  end
end
