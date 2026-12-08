source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.3"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"
# --- gitsalin stack (PRD/02 §6) ---
# CouchDB access: thin repository over the HTTP API (PRD/02 D1, PRD/03).
gem "faraday", "~> 2.9"
gem "faraday-retry", "~> 2.2"
# Background jobs on KeyDB (Redis-compatible) broker (PRD/02 D4, PRD/04).
# Sidekiq 8 refuses to start below Redis 7.0, and KeyDB reports 6.3.4; stay on 7.x
# while the broker is KeyDB.
gem "sidekiq", "~> 7.3"
gem "redis", ">= 4.0.1"
# Sidekiq 7.x is incompatible with connection_pool 3.x (changed Queue#pop arity);
# pin to the 2.x line until we move to Sidekiq 8.
gem "connection_pool", "~> 2.5"
# Password hashing for the CouchDB-backed User model (PRD/06 §5).
gem "bcrypt", "~> 3.1.7"
# Envelope encryption for secrets at rest (PRD/06 §2).
gem "lockbox", "~> 2.3"
# MCP (Model Context Protocol) server at /mcp, exposing the dev API as LLM tools.
gem "mcp", "~> 1.13"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
end
