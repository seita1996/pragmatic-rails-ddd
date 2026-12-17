class Location < ApplicationRecord
  has_many :equipment_items, dependent: :restrict_with_error
  validates :name, presence: true, uniqueness: true
end
