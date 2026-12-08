# Idempotent CouchDB bootstrap: create the app database and Mango indexes (PRD/03 §4,
# PRD/07 §6). Safe to run on every boot/deploy.
module Couch
  module Schema
    INDEXES = [
      { name: "user-email",            fields: %w[type email] },
      { name: "repository-owner",      fields: %w[type owner_id updated_at] },
      { name: "repository-webhook",    fields: %w[type webhook_token] },
      { name: "remote-repo-role",      fields: %w[type repository_id role] },
      { name: "remote-owner-status",   fields: %w[type owner_id role enabled last_status] },
      { name: "credential-owner",      fields: %w[type owner_id] },
      { name: "syncjob-repo",          fields: %w[type repository_id _id] },
      { name: "syncjob-finished",      fields: %w[type repository_id finished_at] },
      { name: "synclog-job",           fields: %w[type sync_job_id] },
      { name: "channel-owner",         fields: %w[type owner_id] },
    ].freeze

    module_function

    def ensure!(client = Couch::Client.instance)
      client.ensure_database!
      INDEXES.each do |idx|
        # CouchDB can briefly 500 on index creation right after a database is created
        # (and two boots may race); retry a few times before giving up.
        with_retries { client.ensure_index(fields: idx[:fields], name: idx[:name]) }
      end
      true
    end

    def with_retries(attempts: 5, delay: 0.5)
      tries = 0
      begin
        yield
      rescue Couch::Error
        tries += 1
        raise if tries >= attempts
        sleep(delay)
        retry
      end
    end
  end
end
