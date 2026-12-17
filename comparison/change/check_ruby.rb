require "csv"
kind, dir, cases = ARGV
if kind == "rails"
  ENV["RAILS_ENV"] ||= "test"
  abort "Rails comparison requires RAILS_ENV=test" unless ENV["RAILS_ENV"] == "test"
  require_relative "../../config/environment"
  # PostgreSQL TEMP table is session-local and independent of app schema.
  ActiveRecord::Base.connection.execute(
    "CREATE TEMP TABLE change_experiment_equipment (id bigserial PRIMARY KEY, state varchar NOT NULL)"
  )
  require File.join(dir, "rails_way.rb")
else
  require File.join(dir, "functional_types.rb")
  require File.join(dir, "functional.rb")
end

mismatches = []
rows = CSV.read(cases, col_sep: "\t", headers: true)
rows.each do |row|
  name = row.fetch("state")
  if kind == "rails"
    item = ChangeRailsEquipment.create!(state: name.underscore)
    label = item.label
    checked_out = item.checkout!
    after = item.reload.state.camelize
  else
    state = ChangeFunctional.const_get(name).new(1)
    label = ChangeFunctional.label(state)
    checked_out, next_state = ChangeFunctional.checkout(state)
    after = next_state.class.name.split("::").last
  end
  actual = { "label" => label, "checkout" => checked_out.to_s, "after" => after }
  actual.each do |key, value|
    mismatches << "MISMATCH:#{name}:#{key}:expected=#{row.fetch(key).inspect}:actual=#{value.inspect}" unless value == row.fetch(key)
  end
end
if mismatches.empty?
  puts "Behavior: #{rows.size} shared cases passed"
else
  warn mismatches.join("\n")
  exit 1
end
