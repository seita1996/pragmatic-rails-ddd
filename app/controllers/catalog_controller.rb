class CatalogController < ApplicationController
  def index
    render json: {
      name: "pragmatic-rails-ddd",
      resources: %w[/categories /locations /borrowers /equipment_items /lending_events],
      examples: {
        checkout: "POST /equipment_items/:id/checkout { borrower_id: 1, days: 7 }",
        return: "POST /equipment_items/:id/return"
      }
    }
  end
end
