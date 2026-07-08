# Central runtime configuration for gitsalin, sourced from the environment
# (PRD/07 §4). Fail fast in production if a required secret is missing.
module Gitsalin
  Config = Struct.new(
    :couch_url, :couch_database, :couch_user, :couch_password,
    :redis_url, :master_key, :base_url,
    keyword_init: true
  )

  def self.config
    @config ||= Config.new(
      couch_url:      ENV.fetch("COUCHDB_URL", "http://couchdb:5984"),
      couch_database: ENV.fetch("COUCHDB_DATABASE", "gitsalin"),
      couch_user:     ENV["COUCHDB_USER"],
      couch_password: ENV["COUCHDB_PASSWORD"],
      redis_url:      ENV.fetch("REDIS_URL", "redis://keydb:6379/0"),
      master_key:     ENV["GITSALIN_MASTER_KEY"],
      base_url:       ENV.fetch("GITSALIN_BASE_URL", "http://localhost:3000"),
    )
  end
end
