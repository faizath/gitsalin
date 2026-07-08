Rails.application.routes.draw do
  # Health & readiness (PRD/07 §5, PRD/09 NFR-031)
  get "healthz" => "health#healthz"
  get "readyz"  => "health#readyz"
  get "up" => "rails/health#show", as: :rails_health_check

  # Authentication (PRD/01 FR-001/002)
  get  "login"    => "sessions#new"
  post "login"    => "sessions#create"
  delete "logout" => "sessions#destroy"
  get  "register" => "registrations#new"
  post "register" => "registrations#create"

  # Authenticated app
  root "dashboard#index"
end
