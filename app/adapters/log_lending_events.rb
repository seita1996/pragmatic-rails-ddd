class LogLendingEvents
  def lending_event(delivery)
    event = delivery.event
    Rails.logger.info("lending event_id=#{delivery.event_id} event=#{event.kind} equipment_id=#{event.equipment_id} occurred_at=#{event.at}")
  end
end
