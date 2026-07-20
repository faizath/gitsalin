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

  # Self-service profile: change own password (PRD/03 §user).
  resource :profile, only: %i[show update]

  # Inbound webhook — opaque per-repo token, HMAC-verified (PRD/01 FR-040)
  post "webhooks/:token" => "webhooks#receive", as: :webhook

  # Streamable HTTP MCP transport (Codex etc.) — deliberately NOT under /mcp*: fast-mcp's
  # RackTransport middleware intercepts any path where path.start_with?("/mcp") is true,
  # which "/mcp-http" itself would satisfy (confirmed the hard way — String#start_with?
  # is a plain substring check, not path-segment-aware).
  post "api/mcp-http" => "mcp_http#receive"

  # Credentials vault (PRD/01 FR-022/023, PRD/08 §8)
  resources :credentials, only: %i[index new create edit update destroy] do
    collection { post :generate_ssh }
  end

  # Developer API key management (create/rotate/delete bearer tokens for /api/v1).
  resources :api_keys, only: %i[index create destroy] do
    member { post :rotate }
  end

  # Developer API — bearer-token authenticated, no session (see Api::V1::BaseController).
  namespace :api do
    namespace :v1 do
      resources :repositories, except: [] do
        member { post :sync }
        resources :destinations, only: %i[index show create destroy], controller: "destinations"
      end
      resources :repository_syncs, only: %i[create]
      resources :users, only: %i[index show create update destroy]
      resources :credentials, only: %i[index show create update destroy]
    end
  end

  # Repositories + nested remotes, sync, jobs (PRD/08 §4/§5/§6)
  resources :repositories do
    member do
      post :sync
      post :regenerate_webhook_secret
    end
    resources :remotes, only: %i[create update destroy] do
      member { post :test }
    end
    resources :jobs, only: %i[show], controller: "sync_jobs"
  end

  # Admin area — user management + instance settings (PRD/01 FR-004/071)
  namespace :admin do
    resources :users, only: %i[index destroy]
    patch "registration" => "settings#registration", as: :registration
  end

  # Public marketing landing page (anonymous) vs. authenticated dashboard.
  root "home#index"
  get "dashboard" => "dashboard#index", as: :dashboard
end
