# Envelope encryption for secrets at rest (PRD/06 §2). The master key lives only
# in the environment; it is never persisted to CouchDB, logs, or backups.
key = ENV["GITSALIN_MASTER_KEY"]

if key.present?
  # Lockbox expects a 32-byte key in hex (64 chars). Derive one deterministically
  # if a longer/shorter value is provided so operators can use `openssl rand -hex 32`.
  Lockbox.master_key =
    if key.match?(/\A[0-9a-fA-F]{64}\z/)
      key
    else
      require "digest"
      Digest::SHA256.hexdigest(key)
    end
elsif Rails.env.production?
  raise "GITSALIN_MASTER_KEY is required in production (PRD/06 §2)"
end
