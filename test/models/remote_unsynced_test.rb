require "test_helper"

class RemoteUnsyncedTest < ActiveSupport::TestCase
  include CouchTestHelper

  test "status filters parse to a subset of the unsynced statuses" do
    assert_equal [ Remote::UNSYNCED_STATUSES, nil ], Remote.unsynced_statuses_from(nil)
    assert_equal [ %w[failed], nil ], Remote.unsynced_statuses_from("failed")
    assert_equal [ %w[never failed], nil ], Remote.unsynced_statuses_from(" never, failed ")
    assert_match(/subset of/, Remote.unsynced_statuses_from("success").last)
    assert_match(/subset of/, Remote.unsynced_statuses_from(",").last)
  end

  test "only the owner's enabled destinations that never synced or failed are listed" do
    require_couch!
    owner = create_user
    repo = create_repository(owner, "app")
    never = create_remote(owner, repo, "never")
    failed = create_remote(owner, repo, "failed")
    create_remote(owner, repo, "success")
    create_remote(owner, repo, "failed", enabled: false)
    create_remote(owner, repo, "failed", role: "source")
    other = create_user
    create_remote(other, create_repository(other, "theirs"), "failed")

    page = Remote.unsynced_for_owner_page(owner._id)

    assert_equal [ failed._id, never._id ].sort, page[:destinations].map(&:_id).sort
    assert_not page[:has_more]
    assert_equal [ failed._id ], Remote.unsynced_for_owner_page(owner._id, statuses: %w[failed])[:destinations].map(&:_id)
  end

  test "pages through unsynced destinations with has_more" do
    require_couch!
    owner = create_user
    repo = create_repository(owner, "app")
    3.times { create_remote(owner, repo, "never") }

    first = Remote.unsynced_for_owner_page(owner._id, limit: 2)
    second = Remote.unsynced_for_owner_page(owner._id, limit: 2, skip: 2)

    assert first[:has_more]
    assert_equal 2, first[:destinations].size
    assert_not second[:has_more]
    assert_equal 3, (first[:destinations] + second[:destinations]).map(&:_id).uniq.size
  end

  test "the presented page names each destination's repository" do
    require_couch!
    owner = create_user
    repo = create_repository(owner, "app")
    create_remote(owner, repo, "failed")

    presented = Remote.present_unsynced_page(Remote.unsynced_for_owner_page(owner._id))

    assert_equal({ "id" => repo._id, "name" => "app" }, presented["destinations"].first["repository"])
  end

  private

  def create_repository(owner, name)
    repository = Repository.new(owner_id: owner._id, name: name)
    repository.save!
    repository
  end

  def create_remote(owner, repository, status, enabled: true, role: "destination")
    remote = Remote.new(owner_id: owner._id, repository_id: repository._id, role: role, name: "mirror",
                        url: "https://git.example.invalid/#{SecureRandom.hex(4)}.git",
                        last_status: status, enabled: enabled)
    remote.save!
    remote
  end
end
