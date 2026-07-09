# A git endpoint attached to a repository — either the single source or a destination
# (PRD/03 §remote). Destinations can be paused (enabled=false, PRD/01 FR-032).
class Remote < CouchModel
  ROLES = %w[source destination].freeze
  STATUSES = %w[success failed never].freeze

  couch_type "remote"

  attribute :owner_id, :repository_id, :role, :name, :url, :transport,
            :credential_id, :enabled, :last_status, :last_synced_at, :last_error

  validates :owner_id, :repository_id, :name, :url, presence: true
  validates :role, inclusion: { in: ROLES }

  def initialize(attrs = {})
    super
    self.enabled = true if enabled.nil?
    self.last_status ||= "never"
    self.transport ||= derive_transport
  end

  def source?
    role == "source"
  end

  def destination?
    role == "destination"
  end

  def credential
    @credential ||= (Credential.find(credential_id) if credential_id)
  end

  # Non-secret representation for display / API. Nests a reduced, non-secret view
  # of the backing credential (never the encrypted `secret`) so callers can see
  # which credential authenticates this destination without a second lookup.
  def public_attributes
    {
      "id" => _id,
      "repository_id" => repository_id,
      "role" => role,
      "name" => name,
      "url" => url,
      "transport" => transport,
      "enabled" => enabled,
      "last_status" => last_status,
      "last_synced_at" => last_synced_at,
      "last_error" => last_error,
      "credential" => credential&.public_attributes,
      "created_at" => created_at,
      "updated_at" => updated_at,
    }
  end

  def derive_transport
    return nil if url.blank?
    url.to_s.start_with?("http://", "https://") ? "https" : "ssh"
  end

  def self.for_repository(repository_id, role: nil)
    selector = { "repository_id" => repository_id }
    selector["role"] = role if role
    where(selector)
  end
end
