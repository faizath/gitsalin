Rails.application.routes.draw do
  # Health & readiness (PRD/07 §5, PRD/09 NFR-031)
  get "healthz" => "health#healthz"
  get "readyz"  => "health#readyz"
  # Rails' own boot check
  get "up" => "rails/health#show", as: :rails_health_check

  # Application routes are added as features land (auth, repositories, webhooks, …).
  root "health#healthz"
end
