# Singleton instance configuration (PRD/03 §instance_setting, PRD/01 FR-071).
# Admin-managed knobs like the registration policy and retention defaults.
class InstanceSetting < CouchModel
  SINGLETON_ID = "instance_setting:global".freeze
  REGISTRATION_POLICIES = %w[open invite_only admin_approval].freeze

  couch_type "instance_setting"

  attribute :registration_policy, :base_url, :min_poll_interval_seconds, :retention

  validates :registration_policy, inclusion: { in: REGISTRATION_POLICIES }

  def initialize(attrs = {})
    super
    self.registration_policy ||= ENV.fetch("GITSALIN_REGISTRATION_POLICY", "open")
    self.min_poll_interval_seconds ||= 300
    self.retention ||= { "keep_jobs_per_repo" => 200, "max_age_days" => 90 }
  end

  # Load-or-build the singleton.
  def self.current
    find(SINGLETON_ID) || new(_id: SINGLETON_ID)
  end

  def save
    self._id ||= SINGLETON_ID
    super
  end

  def open_registration?
    registration_policy == "open"
  end
end
