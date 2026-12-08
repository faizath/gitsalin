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

  # Statuses that count as unsynced. This is the outcome of the last sync attempt,
  # not live drift: a source push that triggers no sync leaves a mirror at "success".
  UNSYNCED_STATUSES = %w[never failed].freeze
  UNSYNCED_SORT = %w[type owner_id role enabled last_status].map { |field| { field => "asc" } }.freeze

  # Parses a comma-separated status filter. Returns [statuses, error]; blank means
  # every unsynced status.
  def self.unsynced_statuses_from(value)
    return [ UNSYNCED_STATUSES, nil ] if value.blank?

    statuses = Array(value).flat_map { |v| v.to_s.split(",") }.map(&:strip).reject(&:empty?).uniq
    invalid = statuses - UNSYNCED_STATUSES
    return [ nil, "status must be a comma-separated subset of: #{UNSYNCED_STATUSES.join(', ')}" ] if invalid.any? || statuses.empty?

    [ statuses, nil ]
  end

  # One owner's enabled destinations whose last sync never ran or failed. Sorted on
  # fields every destination has, so mirrors without a last_synced_at are not dropped
  # by the index and paging stays stable. Fetches limit+1 to detect has_more, like
  # Repository.for_owner_page.
  def self.unsynced_for_owner_page(owner_id, statuses: UNSYNCED_STATUSES, limit: 25, skip: 0)
    limit = limit.to_i.clamp(1, 100)
    skip = [ skip.to_i, 0 ].max
    selector = { "role" => "destination", "enabled" => true, "last_status" => { "$in" => statuses } }

    docs = begin
      for_owner(owner_id, selector, sort: UNSYNCED_SORT, limit: limit + 1, skip: skip)
    rescue Couch::Error
      for_owner(owner_id, selector, limit: limit + 1, skip: skip)
    end
    { destinations: docs.first(limit), has_more: docs.size > limit, limit: limit, skip: skip }
  end

  # API/MCP shape for an unsynced page: each destination with its repository's id and
  # name, loaded in one query.
  def self.present_unsynced_page(page)
    ids = page[:destinations].map(&:repository_id).uniq
    names = ids.empty? ? {} : Repository.where({ "_id" => { "$in" => ids } }).to_h { |r| [ r._id, r.name ] }
    {
      "destinations" => page[:destinations].map do |remote|
        remote.public_attributes.merge("repository" => { "id" => remote.repository_id, "name" => names[remote.repository_id] })
      end,
      "has_more" => page[:has_more], "limit" => page[:limit], "skip" => page[:skip]
    }
  end
end
