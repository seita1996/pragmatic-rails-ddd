class LendingGateway
  def initialize(publisher)
    @publisher = publisher
  end

  # Application-owned port: yield a snapshot, commit an Outcome only on Success.
  # Lock borrower first, then equipment, to serialize new loans for that borrower.
  def execute(command, clock)
    EquipmentItem.transaction do |transaction|
      borrower = command.borrower_id && Borrower.lock.find_by(id: command.borrower_id)
      item = EquipmentItem.lock.find_by(id: command.equipment_id)
      if !item
        Lending::Results.failure(:equipment_not_found)
      elsif command.borrower_id && !borrower
        Lending::Results.failure(:borrower_not_found)
      else
        now = clock.call
        snapshot = read_snapshot(item, borrower, now)
        result = yield(snapshot, now)
        if result.success?
          outcome = result.value!
          persist!(item, outcome)
          event = outcome.event
          LendingEvent.create!(
            equipment_item_id: event.equipment_id, kind: event.kind.to_s,
            borrower_id: event.borrower_id, occurred_at: event.at, due_at: event.due_at
          )
          transaction.after_commit { publish_safely(event) }
        end
        result
      end
    end
  end

  private

  def read_snapshot(item, borrower, now)
    equipment = case item.state
    when "available" then Lending::Types::Available.new(item.id)
    when "on_loan" then Lending::Types::OnLoan.new(item.id, item.borrower_id, item.checked_out_at, item.due_at)
    when "maintenance" then Lending::Types::Maintenance.new(item.id)
    else raise "Unknown persisted state: #{item.state}"
    end
    person = borrower && Lending::Types::Borrower.new(borrower.id, borrower.kind.to_sym)
    overdue = !!(borrower && EquipmentItem.where(borrower_id: borrower.id, state: "on_loan").where("due_at <= ?", now).exists?)
    Lending::Types::Snapshot.new(equipment, person, item.reserved_for_id, overdue)
  end

  def persist!(item, outcome)
    state = outcome.equipment
    attributes = case state
    when Lending::Types::Available
      { state: "available", borrower_id: nil, checked_out_at: nil, due_at: nil }
    when Lending::Types::Maintenance
      { state: "maintenance", borrower_id: nil, checked_out_at: nil, due_at: nil }
    when Lending::Types::OnLoan
      { state: "on_loan", borrower_id: state.borrower_id, checked_out_at: state.checked_out_at, due_at: state.due_at }
    else raise "Unknown outcome state: #{state.class}"
    end
    item.update!(**attributes, reserved_for_id: outcome.reserved_for)
  end

  def publish_safely(event)
    @publisher.publish(event)
  rescue StandardError => error
    # The DB commit has already happened. Notification is best effort; do not
    # tell callers the command failed when its state has actually been committed.
    Rails.logger.error("Lending notification failed: #{error.class}: #{error.message}")
  end
end
