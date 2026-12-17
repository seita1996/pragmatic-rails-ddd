class OutboxEvent < ApplicationRecord
  belongs_to :lending_event
end
