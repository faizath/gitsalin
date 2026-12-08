require "test_helper"

# Following a sync over the API and MCP: /api/v1/me, the jobs endpoints, and the job tools.
class SyncJobsApiTest < ActionDispatch::IntegrationTest
  include CouchTestHelper

  setup do
    require_couch!
    host! "localhost"
    @user = create_user
    @token = api_token_for(@user)
    @repository = Repository.new(owner_id: @user._id, name: "app")
    @repository.save!
    log = SyncLog.new(owner_id: @user._id, sync_job_id: "pending", repository_id: @repository._id)
    log.append(level: :info, msg: "fetching source")
    log.save!
    @job = SyncJob.new(owner_id: @user._id, repository_id: @repository._id, trigger: "manual", status: "partial",
                       log_id: log._id, destinations: [ { "remote_id" => "remote:1", "status" => "failed", "error" => "rejected" } ])
    @job.save!
  end

  test "me returns the key's user and key without the token" do
    get "/api/v1/me", headers: auth

    assert_response :success
    assert_equal @user.email, json.dig("user", "email")
    assert_equal "test", json.dig("api_key", "name")
    assert_not_includes response.body, @token
  end

  test "jobs list, show, and logs follow a sync" do
    get "/api/v1/repositories/#{@repository._id}/jobs", headers: auth
    assert_equal [ @job._id ], json["jobs"].map { |j| j["id"] }

    get "/api/v1/repositories/#{@repository._id}/jobs/#{@job._id}", headers: auth
    assert_response :success
    assert_equal "partial", json["status"]
    assert_equal true, json["finished"]
    assert_equal "rejected", json.dig("destinations", 0, "error")

    get "/api/v1/repositories/#{@repository._id}/jobs/#{@job._id}/logs", headers: auth
    assert_equal [ "fetching source" ], json["lines"].map { |l| l["msg"] }
  end

  test "jobs are scoped to the owner and the repository" do
    other = create_user
    get "/api/v1/repositories/#{@repository._id}/jobs/#{@job._id}", headers: { "Authorization" => "Bearer #{api_token_for(other)}" }
    assert_response :not_found

    second = Repository.new(owner_id: @user._id, name: "other")
    second.save!
    get "/api/v1/repositories/#{second._id}/jobs/#{@job._id}", headers: auth
    assert_response :not_found
    assert_equal "Job not found", json["error"]
  end

  test "the job MCP tools return the same data" do
    result = call_tool("get_sync_job", repository_id: @repository._id, id: @job._id)
    assert_equal "partial", result.dig("structuredContent", "status")

    result = call_tool("get_sync_job_logs", repository_id: @repository._id, id: @job._id)
    assert_equal "fetching source", result.dig("structuredContent", "lines", 0, "msg")

    result = call_tool("list_sync_jobs", repository_id: @repository._id)
    assert_equal [ @job._id ], result.dig("structuredContent", "jobs").map { |j| j["id"] }

    result = call_tool("get_sync_job", repository_id: @repository._id, id: "sync_job:missing")
    assert_equal "Error: Job not found", result.dig("content", 0, "text")
  end

  private

  def auth
    { "Authorization" => "Bearer #{@token}" }
  end

  def call_tool(name, **arguments)
    body = JSON.generate(jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments })
    post "/mcp", params: body, headers: auth.merge("Content-Type" => "application/json",
                                                   "Accept" => "application/json, text/event-stream",
                                                   "MCP-Protocol-Version" => "2025-11-25")
    assert_response :success
    json["result"]
  end

  def json
    JSON.parse(response.body)
  end
end
