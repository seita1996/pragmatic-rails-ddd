namespace :outbox do
  desc "Dispatch one bounded batch of committed lending events"
  task dispatch: :environment do
    publisher = WisperEventPublisher.new
    publisher.subscribe(RecordLendingNotification.new)
    publisher.subscribe(LogLendingEvents.new)
    counts = OutboxDispatcher.new(publisher).dispatch(limit: Integer(ENV.fetch("LIMIT", "100")))
    puts counts.to_json
  end
end
