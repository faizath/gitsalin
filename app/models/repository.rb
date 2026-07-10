# A repository to mirror: one source + N destinations + sync policy (PRD/03 §repository).
# The webhook is addressed by an opaque token (not the _id) and verified with an
# HMAC secret stored encrypted (PRD/06 §7).
class Repository < CouchModel
  HEALTH = %w[healthy degraded failing never-synced].freeze

  couch_type "repository"

  attribute :owner_id, :name, :description,
            :source_remote_id, :destination_remote_ids,
            :webhook_token, :sync_config, :cache_path,
            :health, :last_synced_at, :webhook_signature_required
  encrypts_secret :webhook_secret

  validates :owner_id, :name, presence: true

  def initialize(attrs = {})
    super
    self.destination_remote_ids ||= []
    self.health ||= "never-synced"
    self.webhook_token ||= SecureRandom.urlsafe_base64(24)
    self.webhook_secret ||= SecureRandom.hex(32)
    self.webhook_signature_required = true if webhook_signature_required.nil?
    self.sync_config ||= default_sync_config
  end

  # Whether the inbound webhook must carry a valid HMAC signature. Legacy repos
  # stored before this flag existed (value nil) are treated as required (secure);
  # only an explicit false accepts unsigned webhooks.
  def webhook_signature_required?
    webhook_signature_required != false
  end

  def default_sync_config
    {
      "include_branches" => ["*"],
      "exclude_branches" => [],
      "include_tags" => ["*"],
      "exclude_tags" => [],
      "allow_non_fast_forward" => false, # deletions ALWAYS disabled (PRD/04 §10)
      "poll" => { "enabled" => false, "interval_seconds" => 900 },
    }
  end

  def source_remote
    @source_remote ||= (Remote.find(source_remote_id) if source_remote_id)
  end

  def destinations
    Remote.for_repository(_id, role: "destination")
  end

  def enabled_destinations
    destinations.select { |d| d.enabled }
  end

  def default_cache_path
    "/var/gitsalin/cache/#{_id.tr(':', '-')}.git"
  end

  # Overrides the `attribute :cache_path` reader: fall back to a computed path
  # once the record has an _id. @cache_path is the same ivar the writer sets.
  def cache_path
    @cache_path ||= (default_cache_path if _id)
  end

  def self.find_by_webhook_token(token)
    where({ "webhook_token" => token }, limit: 1).first
  end

  # Paginated, owner-scoped listing. Fetches limit+1 to detect has_more without
  # a separate count query (Mango _find has no total-row-count). When q is
  # present, restricts to repositories whose name, or whose source/destination
  # Remote's name or url, matches it.
  def self.for_owner_page(owner_id, q: nil, limit: 25, skip: 0)
    limit = limit.to_i.clamp(1, 100)
    skip = [skip.to_i, 0].max

    selector = {}
    if q.present?
      ids = matching_repository_ids(owner_id, q)
      return { repositories: [], has_more: false, limit: limit, skip: skip } if ids.empty?
      selector = { "_id" => { "$in" => ids } }
    end

    begin
      docs = for_owner(owner_id, selector, sort: [{ "created_at" => "desc" }], limit: limit + 1, skip: skip)
    rescue Couch::Error
      docs = for_owner(owner_id, selector, limit: limit + 1, skip: skip)
    end
    has_more = docs.size > limit
    { repositories: docs.first(limit), has_more: has_more, limit: limit, skip: skip }
  end

  # Repository ids (scoped to owner_id) whose own name, or whose source/destination
  # Remote's name or url, contains q (case-insensitive substring).
  def self.matching_repository_ids(owner_id, q)
    pattern = "(?i)#{Regexp.escape(q)}"
    by_name = for_owner(owner_id, { "name" => { "$regex" => pattern } }).map(&:_id)
    by_remote = Remote.where({
      "owner_id" => owner_id,
      "$or" => [{ "name" => { "$regex" => pattern } }, { "url" => { "$regex" => pattern } }],
    }).map(&:repository_id)
    (by_name + by_remote).uniq
  end

  # Non-secret representation for the API — never exposes `webhook_secret`.
  def public_attributes
    {
      "id" => _id,
      "name" => name,
      "description" => description,
      "health" => health,
      "webhook_token" => webhook_token,
      "webhook_signature_required" => webhook_signature_required?,
      "last_synced_at" => last_synced_at,
      "created_at" => created_at,
      "updated_at" => updated_at,
    }
  end
end
