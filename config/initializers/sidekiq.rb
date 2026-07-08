# Sidekiq on KeyDB (Redis-compatible broker), PRD/02 D4, PRD/04.
require "sidekiq"

redis_config = { url: Gitsalin.config.redis_url }

Sidekiq.configure_server do |config|
  config.redis = redis_config
end

Sidekiq.configure_client do |config|
  config.redis = redis_config
end
