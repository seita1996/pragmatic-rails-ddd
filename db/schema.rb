# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_17_000100) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "borrowers", force: :cascade do |t|
    t.string "name", null: false
    t.string "kind", default: "employee", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "kind::text = ANY (ARRAY['employee'::character varying::text, 'guest'::character varying::text])", name: "borrowers_valid_kind"
  end

  create_table "categories", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_categories_on_name", unique: true
  end

  create_table "equipment_items", force: :cascade do |t|
    t.string "name", null: false
    t.text "description", default: "", null: false
    t.bigint "category_id", null: false
    t.bigint "location_id", null: false
    t.string "state", default: "available", null: false
    t.bigint "borrower_id"
    t.bigint "checked_out_at"
    t.bigint "due_at"
    t.bigint "reserved_for_id"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["borrower_id", "due_at"], name: "index_equipment_items_on_borrower_id_and_due_at", where: "((state)::text = 'on_loan'::text)"
    t.index ["borrower_id"], name: "index_equipment_items_on_borrower_id"
    t.index ["category_id"], name: "index_equipment_items_on_category_id"
    t.index ["location_id"], name: "index_equipment_items_on_location_id"
    t.index ["reserved_for_id"], name: "index_equipment_items_on_reserved_for_id"
    t.check_constraint "reserved_for_id IS NULL OR borrower_id IS NULL OR reserved_for_id <> borrower_id", name: "no_self_reservation"
    t.check_constraint "state::text <> 'maintenance'::text OR reserved_for_id IS NULL", name: "no_maintenance_reservation"
    t.check_constraint "state::text = 'on_loan'::text AND borrower_id IS NOT NULL AND checked_out_at IS NOT NULL AND due_at IS NOT NULL AND due_at > checked_out_at OR (state::text = ANY (ARRAY['available'::character varying::text, 'maintenance'::character varying::text])) AND borrower_id IS NULL AND checked_out_at IS NULL AND due_at IS NULL", name: "equipment_valid_state"
  end

  create_table "lending_events", force: :cascade do |t|
    t.bigint "equipment_item_id", null: false
    t.string "kind", null: false
    t.bigint "borrower_id"
    t.bigint "occurred_at", null: false
    t.bigint "due_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["equipment_item_id", "id"], name: "index_lending_events_on_equipment_item_id_and_id"
  end

  create_table "lending_notifications", force: :cascade do |t|
    t.bigint "lending_event_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["lending_event_id"], name: "index_lending_notifications_on_lending_event_id", unique: true
  end

  create_table "locations", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_locations_on_name", unique: true
  end

  create_table "outbox_events", force: :cascade do |t|
    t.bigint "lending_event_id", null: false
    t.datetime "available_at", null: false
    t.datetime "published_at"
    t.integer "attempts", default: 0, null: false
    t.string "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["available_at", "id"], name: "index_outbox_pending", where: "(published_at IS NULL)"
    t.index ["lending_event_id"], name: "index_outbox_events_on_lending_event_id", unique: true
    t.check_constraint "attempts >= 0", name: "outbox_nonnegative_attempts"
  end

  add_foreign_key "equipment_items", "borrowers"
  add_foreign_key "equipment_items", "borrowers", column: "reserved_for_id"
  add_foreign_key "equipment_items", "categories"
  add_foreign_key "equipment_items", "locations"
  add_foreign_key "lending_notifications", "lending_events"
  add_foreign_key "outbox_events", "lending_events"
end
