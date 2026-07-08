# Ensure the CouchDB database + Mango indexes exist on boot (PRD/07 §6). Idempotent
# and resilient: a transient CouchDB outage must not crash boot — /readyz reports
# actual readiness, and the rake task `gitsalin:bootstrap` can (re)run it explicitly.
Rails.application.config.after_initialize do
  next if ENV["GITSALIN_SKIP_BOOTSTRAP"].present?

  # Run off the boot thread so a slow/unavailable CouchDB never delays startup.
  Thread.new do
    begin
      Couch::Schema.ensure!
      Rails.logger.info("[gitsalin] CouchDB schema ensured on boot")
    rescue StandardError => e
      Rails.logger.warn("[gitsalin] CouchDB bootstrap deferred: #{e.class}: #{e.message}")
    end
  end
end
