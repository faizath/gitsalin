# Email or outbound-webhook target for sync results (PRD/03 §notification_channel,
# PRD/05 §4). An optional signing secret is stored encrypted (PRD/06 §1).
class NotificationChannel < CouchModel
  KINDS = %w[email webhook].freeze
  EVENTS = %w[success partial failure].freeze

  couch_type "notification_channel"

  attribute :owner_id, :kind, :name, :config, :events, :repository_ids, :enabled
  encrypts_secret :signing_secret

  validates :owner_id, :name, presence: true
  validates :kind, inclusion: { in: KINDS }

  def initialize(attrs = {})
    super
    self.events ||= %w[failure partial]
    self.repository_ids ||= [] # empty = all owner repos (PRD/01 FR-062)
    self.enabled = true if enabled.nil?
    self.config ||= {}
  end

  def applies_to?(repository_id)
    repository_ids.blank? || repository_ids.include?(repository_id)
  end

  def wants?(event)
    events.include?(event.to_s)
  end
end
