# Security-relevant action log (PRD/03 §audit_event, PRD/06 §10). Metadata never
# contains secrets.
class AuditEvent < CouchModel
  couch_type "audit_event"

  attribute :owner_id, :actor_id, :action, :target, :ip, :metadata

  def initialize(attrs = {})
    super
    self.metadata ||= {}
  end

  # Convenience recorder that never raises into the request path.
  def self.record(action:, actor: nil, target: nil, request: nil, owner_id: nil, metadata: {})
    event = new(
      action: action.to_s,
      actor_id: actor&._id,
      owner_id: owner_id || actor&._id,
      target: target,
      ip: request&.remote_ip,
      metadata: LogRedactor.redact(metadata.to_json).then { |j| JSON.parse(j) },
    )
    event.save
    event
  rescue StandardError => e
    Rails.logger.warn("[gitsalin] audit record failed: #{e.class}: #{e.message}")
    nil
  end
end
