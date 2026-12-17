class CreateLendingOutbox < ActiveRecord::Migration[8.1]
  def change
    create_table :outbox_events do |t|
      t.references :lending_event, null: false, foreign_key: true, index: { unique: true }
      t.datetime :available_at, null: false
      t.datetime :published_at
      t.integer :attempts, null: false, default: 0
      t.string :last_error
      t.timestamps

      t.index [:available_at, :id], where: "published_at IS NULL", name: "index_outbox_pending"
      t.check_constraint "attempts >= 0", name: "outbox_nonnegative_attempts"
    end

    # Example durable, idempotent consumer. Each event may be handled once here.
    create_table :lending_notifications do |t|
      t.references :lending_event, null: false, foreign_key: true, index: { unique: true }
      t.timestamps
    end
  end
end
