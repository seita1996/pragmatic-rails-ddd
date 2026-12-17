class LogLendingEvents
  def lending_event(event)
    Rails.logger.info("lending event=#{event.kind} equipment_id=#{event.equipment_id} occurred_at=#{event.at}")
  end
end
