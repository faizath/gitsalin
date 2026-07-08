# Liveness and readiness endpoints (PRD/07 §5, PRD/09 NFR-031). No auth, no secrets.
class HealthController < ActionController::Base
  # These endpoints must never redirect (force_ssl) or require a session.
  def healthz
    render plain: "ok", status: :ok
  end

  # Readiness verifies the app can reach its dependencies: CouchDB and KeyDB.
  def readyz
    checks = {
      couchdb: couch_ok?,
      keydb: redis_ok?,
    }
    ok = checks.values.all?
    render json: { status: ok ? "ready" : "degraded", checks: checks },
           status: ok ? :ok : :service_unavailable
  end

  private

  def couch_ok?
    Couch::Client.instance.up?
  rescue StandardError
    false
  end

  def redis_ok?
    require "redis"
    Redis.new(url: Gitsalin.config.redis_url).ping == "PONG"
  rescue StandardError
    false
  end
end
