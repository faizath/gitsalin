require "test_helper"

class RepositoryTest < ActiveSupport::TestCase
  test "new repositories sync additively" do
    repository = Repository.new(name: "app")

    assert_equal "additive", repository.sync_mode
    assert_not repository.exact_mirror?
    assert_equal "additive", repository.public_attributes["sync_mode"]
  end

  test "repositories saved before sync_mode existed stay additive" do
    repository = Repository.new(name: "app", sync_config: { "include_branches" => [ "*" ] })

    assert_equal "additive", repository.sync_mode
  end

  test "exact mode needs the repository name as confirmation" do
    repository = Repository.new(name: "app")

    assert_match(/confirm_name/, repository.change_sync_mode("exact"))
    assert_match(/confirm_name/, repository.change_sync_mode("exact", confirm_name: "other"))
    assert_equal "additive", repository.sync_mode

    assert_nil repository.change_sync_mode("exact", confirm_name: "app")
    assert repository.exact_mirror?
  end

  test "switching back to additive needs no confirmation" do
    repository = Repository.new(name: "app")
    repository.change_sync_mode("exact", confirm_name: "app")

    assert_nil repository.change_sync_mode("additive")
    assert_equal "additive", repository.sync_mode
  end

  test "unknown sync modes are rejected" do
    repository = Repository.new(name: "app")

    assert_match(/must be one of/, repository.change_sync_mode("mirror"))
    assert_equal "additive", repository.sync_mode
  end
end
