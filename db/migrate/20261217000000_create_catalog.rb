class CreateCatalog < ActiveRecord::Migration[8.1]
  def change
    create_table :categories do |t|
      t.string :name, null: false
      t.timestamps
    end
    add_index :categories, :name, unique: true
    create_table :locations do |t|
      t.string :name, null: false
      t.timestamps
    end
    add_index :locations, :name, unique: true
    create_table :borrowers do |t|
      t.string :name, null: false
      t.string :kind, null: false, default: "employee"
      t.timestamps
    end
    add_check_constraint :borrowers, "kind IN ('employee', 'guest')", name: "borrowers_valid_kind"

    create_table :equipment_items do |t|
      t.string :name, null: false
      t.text :description, null: false, default: ""
      t.references :category, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.string :state, null: false, default: "available"
      t.references :borrower, foreign_key: true
      t.bigint :checked_out_at
      t.bigint :due_at
      t.references :reserved_for, foreign_key: { to_table: :borrowers }
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :equipment_items, <<~SQL.squish, name: "equipment_valid_state"
      (state = 'on_loan' AND borrower_id IS NOT NULL AND checked_out_at IS NOT NULL AND due_at IS NOT NULL AND due_at > checked_out_at)
      OR (state IN ('available', 'maintenance') AND borrower_id IS NULL AND checked_out_at IS NULL AND due_at IS NULL)
    SQL
    add_check_constraint :equipment_items, "state <> 'maintenance' OR reserved_for_id IS NULL", name: "no_maintenance_reservation"
    add_check_constraint :equipment_items, "reserved_for_id IS NULL OR borrower_id IS NULL OR reserved_for_id <> borrower_id", name: "no_self_reservation"
    add_index :equipment_items, [:borrower_id, :due_at], where: "state = 'on_loan'"

    create_table :lending_events do |t|
      t.bigint :equipment_item_id, null: false
      t.string :kind, null: false
      t.bigint :borrower_id
      t.bigint :occurred_at, null: false
      t.bigint :due_at
      t.timestamps
    end
    # The historical audit log keeps identifiers even if catalog entries are deleted.
    add_index :lending_events, [:equipment_item_id, :id]
  end
end
