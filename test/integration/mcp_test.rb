require "test_helper"

# The MCP endpoint end to end: auth, both protocol eras, the HTTP status codes the
# 2026-07-28 Streamable HTTP transport specifies, and owner scoping in the tools.
class McpTest < ActionDispatch::IntegrationTest
  include CouchTestHelper

  MODERN = "2026-07-28".freeze
  LEGACY = "2025-11-25".freeze

  setup do
    require_couch!
    host! "localhost"
    @user = create_user
    @token = api_token_for(@user)
  end

  # --- auth ---

  test "a missing key is refused with a bearer challenge" do
    post "/mcp", params: rpc("tools/list"), headers: legacy_headers(token: nil)

    assert_response :unauthorized
    assert_match(/\ABearer/, response.headers["WWW-Authenticate"])
  end

  test "an unknown key is refused" do
    post "/mcp", params: rpc("tools/list"), headers: legacy_headers(token: "gsk_not-a-real-key")

    assert_response :unauthorized
  end

  test "a disabled user's key is refused" do
    user = create_user(status: "disabled")
    post "/mcp", params: rpc("tools/list"), headers: legacy_headers(token: api_token_for(user))

    assert_response :unauthorized
  end

  # --- legacy (initialize) era ---

  test "an initialize-based client can list and call tools" do
    post "/mcp", params: rpc("initialize", protocolVersion: LEGACY, capabilities: {},
                                           clientInfo: { name: "test", version: "1" }),
                 headers: legacy_headers(version: nil)
    assert_response :success
    assert_equal LEGACY, json.dig("result", "protocolVersion")

    post "/mcp", params: rpc("tools/list"), headers: legacy_headers
    assert_response :success
    names = json.dig("result", "tools").map { |t| t["name"] }
    assert_equal names.sort, names
    assert_includes names, "list_repositories"

    post "/mcp", params: rpc("tools/call", name: "list_repositories", arguments: {}), headers: legacy_headers
    assert_response :success
    assert_equal false, json.dig("result", "isError")
    assert_equal [], json.dig("result", "structuredContent", "repositories")
  end

  test "the older /api/mcp-http URL serves the same endpoint" do
    post "/api/mcp-http", params: rpc("tools/list"), headers: legacy_headers
    assert_response :success
    assert json.dig("result", "tools").any?
  end

  # --- 2026-07-28 era ---

  test "a 2026-07-28 client can discover, list, and call tools" do
    post "/mcp", params: modern_rpc("server/discover"), headers: modern_headers("server/discover")
    assert_response :success
    assert_includes json.dig("result", "supportedVersions"), MODERN

    post "/mcp", params: modern_rpc("tools/list"), headers: modern_headers("tools/list")
    assert_response :success
    assert_equal "private", json.dig("result", "cacheScope")
    assert json.dig("result", "tools").any? { |t| t["name"] == "get_repository" }

    post "/mcp", params: modern_rpc("tools/call", name: "list_repositories", arguments: {}),
                 headers: modern_headers("tools/call", name: "list_repositories")
    assert_response :success
    assert_equal false, json.dig("result", "isError")
  end

  test "an invalid Origin is refused" do
    post "/mcp", params: rpc("tools/list"), headers: legacy_headers.merge("Origin" => "https://evil.example")

    assert_response :forbidden
  end

  test "a notification is acknowledged with 202" do
    post "/mcp", params: JSON.generate(jsonrpc: "2.0", method: "notifications/initialized"), headers: legacy_headers

    assert_response :accepted
    assert_empty response.body
  end

  test "an unknown method is 404 with -32601 on the modern path" do
    post "/mcp", params: modern_rpc("nope/nothing"), headers: modern_headers("nope/nothing")

    assert_response :not_found
    assert_equal(-32601, json.dig("error", "code"))
  end

  test "GET is not allowed" do
    get "/mcp", headers: legacy_headers

    assert_response :method_not_allowed
  end

  # --- admin tools ---

  test "non-admin keys see no admin tools and cannot call them" do
    post "/mcp", params: rpc("tools/list"), headers: legacy_headers
    names = json.dig("result", "tools").map { |t| t["name"] }
    assert_not_includes names, "list_users"

    post "/mcp", params: rpc("tools/call", name: "list_users", arguments: {}), headers: legacy_headers
    assert json["error"] || json.dig("result", "isError"), "expected list_users to be refused"
  end

  test "admin keys see and can call admin tools" do
    admin = create_user(admin: true)
    headers = legacy_headers(token: api_token_for(admin))

    post "/mcp", params: rpc("tools/list"), headers: headers
    assert_includes json.dig("result", "tools").map { |t| t["name"] }, "list_users"

    post "/mcp", params: rpc("tools/call", name: "list_users", arguments: {}), headers: headers
    assert_equal false, json.dig("result", "isError")
  end

  # --- owner scoping, one per tool family ---

  test "repository tools only see the caller's repositories" do
    assert_not_found call_tool("get_repository", { id: other_repository._id }), "Repository not found"
  end

  test "destination tools only see the caller's repositories" do
    assert_not_found call_tool("list_repository_destinations", { repository_id: other_repository._id }),
                     "Repository not found"
  end

  test "sync tools only see the caller's repositories" do
    assert_not_found call_tool("trigger_repository_sync", { repository_id: other_repository._id }),
                     "Repository not found"
  end

  test "credential tools only see the caller's credentials" do
    other = Credential.new(owner_id: create_user._id, name: "theirs", auth_type: "pat")
    other.secret = "ghp_theirs"
    other.save!

    assert_not_found call_tool("get_credential", { id: other._id }), "Credential not found"
  end

  test "unexpected errors reach the caller without their details" do
    # Repository inherits find from CouchModel, so removing this override restores it.
    Repository.define_singleton_method(:find) { |_id| raise Couch::Error, "couch internals at http://couchdb:5984" }
    result = call_tool("get_repository", { id: "repository:any" })

    assert_equal true, result["isError"]
    assert_equal "Error: Internal error", result.dig("content", 0, "text")
  ensure
    Repository.singleton_class.remove_method(:find)
  end

  test "user tools find users for admins" do
    admin = create_user(admin: true)
    result = call_tool("get_user", { id: "user:missing" }, token: api_token_for(admin))

    assert_not_found result, "User not found"
  end

  private

  def other_repository
    repository = Repository.new(owner_id: create_user._id, name: "theirs")
    repository.save!
    repository
  end

  def call_tool(name, arguments, token: @token)
    post "/mcp", params: rpc("tools/call", name: name, arguments: arguments), headers: legacy_headers(token: token)
    assert_response :success
    json["result"]
  end

  def assert_not_found(result, message)
    assert_equal true, result["isError"]
    assert_equal "Error: #{message}", result.dig("content", 0, "text")
  end

  def rpc(method, **params)
    body = { jsonrpc: "2.0", id: SecureRandom.hex(4), method: method }
    body[:params] = params unless params.empty?
    JSON.generate(body)
  end

  def modern_rpc(method, **params)
    meta = { "io.modelcontextprotocol/protocolVersion" => MODERN,
             "io.modelcontextprotocol/clientCapabilities" => {} }
    rpc(method, **params, _meta: meta)
  end

  def legacy_headers(token: @token, version: LEGACY)
    headers = { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }
    headers["Authorization"] = "Bearer #{token}" if token
    headers["MCP-Protocol-Version"] = version if version
    headers
  end

  def modern_headers(method, name: nil)
    headers = legacy_headers(version: MODERN).merge("Mcp-Method" => method)
    headers["Mcp-Name"] = name if name
    headers
  end

  def json
    JSON.parse(response.body)
  end
end
