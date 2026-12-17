require_relative "test_helper"

class TransactionLimitTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  test "Failure alone does not roll back Active Record writes" do
    name = "transaction-experiment"
    Category.where(name: name).delete_all
    result = Category.transaction do
      Category.create!(name: name)
      Lending::Results.failure(:invalid_action)
    end
    assert result.failure?
    assert Category.exists?(name: name), "The return value is not an exception"
  ensure
    Category.where(name: name).delete_all
  end

  test "an exception rolls back both state and audit data" do
    LendingEvent.delete_all
    EquipmentItem.delete_all
    Borrower.delete_all
    Category.delete_all
    Location.delete_all
    category = Category.create!(name: "Test")
    location = Location.create!(name: "Test")
    borrower = Borrower.create!(name: "Test", kind: "employee")
    item = EquipmentItem.create!(name: "Test", category: category, location: location)
    publisher = Object.new
    published = []
    publisher.define_singleton_method(:publish) { |event| published << event }

    gateway = LendingGateway.new(publisher)
    command = Lending::Types::Command.new(:checkout, item.id, borrower.id, 1)
    assert_raises(RuntimeError) do
      EquipmentItem.transaction do
        assert LendingWorkflow.build(gateway, -> { 1_800_000_000 }).call(command).success?
        raise "outer transaction failed"
      end
    end
    assert_equal "available", item.reload.state
    assert_equal 0, LendingEvent.count
    assert_empty published
  end
end
