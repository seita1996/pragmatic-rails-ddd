Rails.application.routes.draw do
  root to: "catalog#index"
  resources :categories
  resources :locations
  resources :borrowers
  resources :equipment_items, only: [:index, :show, :create, :update, :destroy] do
    member do
      post :checkout, to: "lending#checkout"
      post :return, to: "lending#return_item"
      post :extend, to: "lending#extend_loan"
      post :reserve, to: "lending#reserve"
      post :cancel_reservation, to: "lending#cancel_reservation"
      post :start_maintenance, to: "lending#start_maintenance"
      post :finish_maintenance, to: "lending#finish_maintenance"
    end
  end
  resources :lending_events, only: [:index]
end
