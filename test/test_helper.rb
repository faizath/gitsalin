ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Add more helper methods to be used by all tests here...
  end
end

# Tests that touch persisted models need a reachable CouchDB. Point COUCHDB_URL (and
# COUCHDB_USER/COUCHDB_PASSWORD) at a disposable server and COUCHDB_DATABASE at a test
# database; without one these tests are skipped with the reason.
module CouchTestHelper
  def require_couch!
    skip "CouchDB not reachable at #{Gitsalin.config.couch_url}" unless CouchTestHelper.ready?
  end

  def self.ready?
    return @ready unless @ready.nil?
    @ready = Couch::Client.instance.up? && (Couch::Schema.ensure! || true)
  rescue StandardError
    @ready = false
  end

  def create_user(admin: false, status: "active")
    user = User.new(email: "user-#{SecureRandom.hex(6)}@example.invalid", password: "Test-password-123",
                    role: admin ? "admin" : "user", status: status)
    user.save!
    user
  end

  def api_token_for(user)
    ApiKey.generate(owner_id: user._id, name: "test").last
  end
end
