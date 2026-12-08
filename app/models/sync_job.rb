# One sync run with per-destination results and timing (PRD/03 §sync_job, PRD/04 §1).
# The `_id` is time-sortable (ULID-like) so history lists in chronological order.
class SyncJob < CouchModel
  TRIGGERS = %w[webhook manual scheduled retry].freeze
  STATUSES = %w[queued running success partial failed canceled].freeze

  couch_type "sync_job"

  attribute :owner_id, :repository_id, :trigger, :status,
            :source_ref_summary, :destinations, :log_id,
            :queued_at, :started_at, :finished_at, :duration_ms, :retry_of,
            # when present, restrict this run to these destination remotes (used by
            # retries to target only the destinations that previously failed)
            :target_remote_ids

  validates :owner_id, :repository_id, presence: true
  validates :trigger, inclusion: { in: TRIGGERS }
  validates :status, inclusion: { in: STATUSES }

  def initialize(attrs = {})
    super
    self.status ||= "queued"
    self.destinations ||= []
    self.queued_at ||= Time.now.utc.iso8601
  end

  # Time-sortable id: <sortable-timestamp>-<random>, prefixed with the couch type.
  def save
    self._id ||= "#{self.class.couch_type}:#{sortable_token}"
    super
  end

  def self.for_repository(repository_id, limit: 50)
    # newest first: descending _id (which is time-ordered)
    where({ "repository_id" => repository_id }, sort: [{ "_id" => "desc" }], limit: limit)
  rescue Couch::Error
    # falls back to unsorted if the index/sort isn't available
    where({ "repository_id" => repository_id }, limit: limit)
  end

  def public_attributes
    {
      "id" => _id,
      "repository_id" => repository_id,
      "trigger" => trigger,
      "status" => status,
      "target_remote_ids" => target_remote_ids,
      "queued_at" => queued_at,
      "started_at" => started_at,
      "finished_at" => finished_at,
      "duration_ms" => duration_ms,
    }
  end

  # Status plus per-destination results and the source summary, for callers that
  # follow a run to completion.
  def detailed_attributes
    public_attributes.merge(
      "source_ref_summary" => source_ref_summary,
      "destinations" => destinations,
      "finished" => finished?
    )
  end

  def finished?
    %w[success partial failed canceled].include?(status)
  end

  # The job, if it belongs to the repository.
  def self.find_for_repository(repository, id)
    job = find(id)
    job if job && job.repository_id == repository._id
  end

  # Redacted log lines of the run ([] until the run records a log).
  def log_lines
    log_id ? (SyncLog.find(log_id)&.lines || []) : []
  end

  private

  def sortable_token
    # microsecond timestamp keeps lexical order == chronological order
    ts = (Time.now.utc.to_f * 1_000_000).to_i.to_s.rjust(20, "0")
    "#{ts}-#{SecureRandom.hex(4)}"
  end
end
