# Idempotent CouchDB bootstrap: create the app database and Mango indexes (PRD/03 §4,
# PRD/07 §6). Safe to run on every boot/deploy.
module Couch
  module Schema
    INDEXES = [
      { name: "user-email",            fields: %w[type email] },
      { name: "repository-owner",      fields: %w[type owner_id updated_at] },
      { name: "repository-webhook",    fields: %w[type webhook_token] },
      { name: "remote-repo-role",      fields: %w[type repository_id role] },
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
        client.ensure_index(fields: idx[:fields], name: idx[:name])
      end
      true
    end
  end
end
