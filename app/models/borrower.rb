class Borrower < ApplicationRecord
  has_many :loans, class_name: "EquipmentItem", dependent: :restrict_with_error
  has_many :reservations, class_name: "EquipmentItem", foreign_key: :reserved_for_id, dependent: :restrict_with_error
  validates :name, presence: true
  validates :kind, inclusion: { in: %w[employee guest] }
end
