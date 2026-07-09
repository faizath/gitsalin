# Developer API bearer token (PRD-adjacent: dev API). Unlike `encrypts_secret` fields
# (Credential, Repository#webhook_secret), the plaintext is never stored or recoverable —
# only a SHA-256 digest is kept, and the token is shown to the user exactly once, at
# creation or rotation time (same trust model as a GitHub PAT).
class ApiKey < CouchModel
  couch_type "api_key"

  attribute :owner_id, :name, :token_digest, :token_prefix, :last_used_at

  validates :owner_id, :name, :token_digest, presence: true

  def self.generate(owner_id:, name:)
    token = new_token
    key = create(owner_id: owner_id, name: name,
                 token_digest: digest(token), token_prefix: token[0, 12])
    [key, token]
  end

  # Rotate this key's token in place — same record/id, new secret. The old token stops
  # authenticating immediately since only the digest is compared.
  def rotate!
    token = self.class.new_token
    self.token_digest = self.class.digest(token)
    self.token_prefix = token[0, 12]
    save
    token
  end

  # Look up a key by presented bearer token, touching last_used_at on success.
  def self.authenticate(token)
    return nil if token.blank?
    key = where({ "token_digest" => digest(token) }, limit: 1).first
    return nil unless key
    key.update(last_used_at: Time.now.utc.iso8601)
    key
  end

  def public_attributes
    {
      "id" => _id,
      "name" => name,
      "token_prefix" => token_prefix,
      "last_used_at" => last_used_at,
      "created_at" => created_at,
    }
  end

  def self.new_token
    "gsk_#{SecureRandom.urlsafe_base64(32)}"
  end

  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end
end
