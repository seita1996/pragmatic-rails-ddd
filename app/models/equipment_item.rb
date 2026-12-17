class EquipmentItem < ApplicationRecord
  belongs_to :category
  belongs_to :location
  belongs_to :borrower, optional: true
  belongs_to :reserved_for, class_name: "Borrower", optional: true
  validates :name, presence: true
end
