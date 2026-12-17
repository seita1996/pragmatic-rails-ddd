require "minitest/autorun"
require "ripper"

class ArchitectureTest < Minitest::Test
  # Deliberately a local heuristic, not an effect system. Reflection and indirect
  # effects can bypass token checks; the experiments document those limits.
  def test_domain_no_rails_database_or_wall_clock_dependencies
    Dir[File.expand_path("../app/domain/**/*.rb", __dir__)].each do |path|
      code = Ripper.lex(File.read(path))
      constants = code.filter_map { |(_, kind, token, _)| token if kind == :on_const }
      forbidden = constants & %w[Rails ActiveRecord ApplicationRecord Wisper Time Date SecureRandom EquipmentItem BorrowerRecord]
      assert_empty forbidden, path
    end
  end
end
