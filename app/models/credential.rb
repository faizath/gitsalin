# A git authentication credential — PAT/HTTPS token or SSH deploy key (PRD/03 §credential,
# PRD/06 §1). The secret material is encrypted at rest; only fingerprints/public keys
# and the username are safe to display.
class Credential < CouchModel
  AUTH_TYPES = %w[pat ssh].freeze

  couch_type "credential"

  attribute :owner_id, :name, :auth_type, :username, :ssh_public_key, :fingerprint
  encrypts_secret :secret # PAT token OR SSH private key

  validates :owner_id, :name, presence: true
  validates :auth_type, inclusion: { in: AUTH_TYPES }

  def pat?
    auth_type == "pat"
  end

  def ssh?
    auth_type == "ssh"
  end

  # Non-secret representation for display / API (never exposes `secret`).
  def public_attributes
    {
      "id" => _id,
      "name" => name,
      "auth_type" => auth_type,
      "username" => username,
      "ssh_public_key" => ssh_public_key,
      "fingerprint" => fingerprint,
    }
  end
end
