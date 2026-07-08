# Redacted log lines for a sync job, stored separately to bound document size
# (PRD/03 §sync_log). Lines never contain secrets (PRD/06 §4).
class SyncLog < CouchModel
  couch_type "sync_log"

  attribute :owner_id, :sync_job_id, :repository_id, :lines

  validates :owner_id, :sync_job_id, presence: true

  def initialize(attrs = {})
    super
    self.lines ||= []
  end

  # Append a redacted line. Redaction happens at the boundary (PRD/06 §4).
  def append(level:, msg:)
    lines << {
      "ts" => Time.now.utc.iso8601,
      "level" => level.to_s,
      "msg" => LogRedactor.redact(msg.to_s),
    }
    self
  end
end
