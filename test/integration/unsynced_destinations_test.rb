require "test_helper"

# The unsynced mirrors listing through the API, the MCP tool, and the dashboard.
class UnsyncedDestinationsTest < ActionDispatch::IntegrationTest
  include CouchTestHelper

  setup do
    require_couch!
    host! "localhost"
    @user = create_user
    @token = api_token_for(@user)
    @repository = Repository.new(owner_id: @user._id, name: "app")
    @repository.save!
    @failed = create_destination(@user, @repository, "failed", last_error: "authentication failed")
    @synced = create_destination(@user, @repository, "success")
  end

  test "the API requires a key" do
    get "/api/v1/destinations/unsynced"

    assert_response :unauthorized
  end

  test "the API lists only the caller's unsynced mirrors with their repository" do
    other = create_user
    other_repo = Repository.new(owner_id: other._id, name: "theirs")
    other_repo.save!
    create_destination(other, other_repo, "failed")

    get "/api/v1/destinations/unsynced", headers: auth

    assert_response :success
    assert_equal [ @failed._id ], json["destinations"].map { |d| d["id"] }
    assert_equal({ "id" => @repository._id, "name" => "app" }, json["destinations"].first["repository"])
    assert_equal({ "has_more" => false, "limit" => 25, "skip" => 0 }, json.slice("has_more", "limit", "skip"))
  end

  test "the API filters by status and rejects unknown statuses" do
    never = create_destination(@user, @repository, "never")

    get "/api/v1/destinations/unsynced", params: { status: "never" }, headers: auth
    assert_equal [ never._id ], json["destinations"].map { |d| d["id"] }

    get "/api/v1/destinations/unsynced", params: { status: "success" }, headers: auth
    assert_response :unprocessable_entity
    assert_match(/subset of/, json["error"])
  end

  test "the API paginates" do
    create_destination(@user, @repository, "never")

    get "/api/v1/destinations/unsynced", params: { limit: 1 }, headers: auth
    assert json["has_more"]

    get "/api/v1/destinations/unsynced", params: { limit: 1, skip: 1 }, headers: auth
    assert_not json["has_more"]
    assert_equal 1, json["destinations"].size
  end

  test "the MCP tool returns the same listing" do
    body = JSON.generate(jsonrpc: "2.0", id: 1, method: "tools/call",
                         params: { name: "list_unsynced_destinations", arguments: {} })
    post "/mcp", params: body, headers: auth.merge("Content-Type" => "application/json",
                                                   "Accept" => "application/json, text/event-stream",
                                                   "MCP-Protocol-Version" => "2025-11-25")

    assert_response :success
    assert_equal false, json.dig("result", "isError")
    assert_equal [ @failed._id ], json.dig("result", "structuredContent", "destinations").map { |d| d["id"] }
  end

  test "the dashboard links to the unsynced mirrors page" do
    sign_in

    get "/dashboard"
    assert_response :success
    assert_select "a[href='/dashboard/unsynced']", text: "Unsynced (1)"

    get "/dashboard/unsynced"
    assert_response :success
    assert_select ".dest-row", 1
    assert_select ".err", text: "authentication failed"
    assert_select "form[action='/repositories/#{@repository._id}/sync'] input[name='target_remote_ids[]'][value='#{@failed._id}']"
  end

  test "the unsynced page says when everything is in sync" do
    @failed.last_status = "success"
    @failed.save!
    sign_in

    get "/dashboard/unsynced"

    assert_select ".empty", text: /All mirrors are in sync/
  end

  private

  def auth
    { "Authorization" => "Bearer #{@token}" }
  end

  def sign_in
    post "/login", params: { email: @user.email, password: "Test-password-123" }
    assert_redirected_to "/dashboard"
  end

  def create_destination(owner, repository, status, last_error: nil)
    remote = Remote.new(owner_id: owner._id, repository_id: repository._id, role: "destination", name: "mirror",
                        url: "https://git.example.invalid/#{SecureRandom.hex(4)}.git",
                        last_status: status, last_error: last_error)
    remote.save!
    remote
  end

  def json
    JSON.parse(response.body)
  end
end
