require "active_support/core_ext/integer/time"
require "uri"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # TLS is expected in production behind a terminating reverse proxy (PRD/07 §9), but
  # can be disabled via FORCE_SSL=false for local/HTTP evaluation (PRD/07 §4). When SSL
  # is off, do not mark cookies Secure or the session is dropped over plain HTTP.
  ssl_enabled = ENV.fetch("FORCE_SSL", "true") == "true"
  config.assume_ssl = ssl_enabled
  config.force_ssl = ssl_enabled

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  # config.cache_store = :mem_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  # config.active_job.queue_adapter = :resque

  # Email is delivered over SMTP, configured entirely from the environment. When
  # SMTP_ADDRESS is blank, delivery is disabled so a missing/broken mail server never
  # blocks a sync; raise_delivery_errors stays false so a bad server never raises either.
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.perform_deliveries = ENV["SMTP_ADDRESS"].present?
  config.action_mailer.raise_delivery_errors = false
  config.action_mailer.smtp_settings = {
    address: ENV["SMTP_ADDRESS"].presence,
    port: ENV.fetch("SMTP_PORT", 587).to_i,
    user_name: ENV["SMTP_USER_NAME"].presence,
    password: ENV["SMTP_PASSWORD"].presence,
    authentication: ENV.fetch("SMTP_AUTHENTICATION", "plain"),
    enable_starttls_auto: ENV.fetch("SMTP_ENABLE_STARTTLS_AUTO", "true") == "true",
    domain: ENV["SMTP_DOMAIN"].presence,
  }.compact

  # Host used by links generated in mailer templates — derived from the configured base
  # URL (read from ENV here since the Gitsalin initializer loads after this file).
  mailer_base = URI.parse(ENV.fetch("GITSALIN_BASE_URL", "http://localhost:3000"))
  config.action_mailer.default_url_options = { host: mailer_base.host, protocol: mailer_base.scheme }

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Enable DNS rebinding protection and other `Host` header attacks.
  # config.hosts = [
  #   "example.com",     # Allow requests from example.com
  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
