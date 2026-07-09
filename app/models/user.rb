# Account & authentication (PRD/03 §user, PRD/06 §5). CouchDB-backed, using
# ActiveModel's has_secure_password (bcrypt) — no ActiveRecord/Devise (PRD/02 D2).
class User < CouchModel
  include ActiveModel::SecurePassword

  ROLES = %w[admin user].freeze
  STATUSES = %w[active disabled].freeze
  NOTIFY = %w[off on_failure always].freeze

  couch_type "user"

  attribute :email, :password_digest, :role, :status, :notification_prefs

  has_secure_password

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :role, inclusion: { in: ROLES }
  validates :status, inclusion: { in: STATUSES }
  validate :email_is_unique

  def initialize(attrs = {})
    super
    self.role ||= "user"
    self.status ||= "active"
    self.notification_prefs ||= { "email" => "on_failure" }
  end

  def admin?
    role == "admin"
  end

  def active?
    status == "active"
  end

  # Look up by email for login (PRD/03 §4 index on email).
  def self.find_by_email(email)
    where({ "email" => email.to_s.downcase }, limit: 1).first
  end

  # First registered user becomes admin (PRD/01 FR-001).
  def self.none?
    where({}, limit: 1).empty?
  end

  # All users, newest first — for the admin user list.
  def self.recent
    all.sort_by { |u| u.created_at.to_s }.reverse
  end

  def self.admins
    where({ "role" => "admin" })
  end

  # Non-secret representation for the API — never exposes password_digest.
  def public_attributes
    { "id" => _id, "email" => email, "role" => role, "status" => status, "created_at" => created_at }
  end

  def save
    self.email = email.to_s.downcase.strip if email
    super
  end

  private

  def email_is_unique
    return if email.blank?
    existing = self.class.find_by_email(email)
    errors.add(:email, "is already taken") if existing && existing._id != _id
  end
end
