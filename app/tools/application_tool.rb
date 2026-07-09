# Base for every MCP tool. Authenticates the same way as Api::V1::BaseController
# (Authorization: Bearer <ApiKey token>) since MCP callers use the same keys as the
# HTTP dev API — there is no session/cookie available here.
class ApplicationTool < FastMcp::Tool
  authorize { !current_api_user.nil? }

  # fast-mcp's own StandardError rescue (lib/mcp/server.rb#handle_tools_call) appends
  # the full backtrace to the error text sent back to the caller. Our tools raise
  # plain business-logic errors (e.g. "Repository not found") — reformat those into
  # the same clean { error: "..." } shape the HTTP API returns, instead of leaking
  # internal file paths. Dry-schema's own InvalidArgumentsError already gets a clean
  # message from fast-mcp and is left alone.
  def call_with_schema_validation!(**args)
    super
  rescue FastMcp::Tool::InvalidArgumentsError
    raise
  rescue StandardError => e
    [{ content: [{ type: "text", text: "Error: #{e.message}" }], isError: true }, _meta]
  end

  private

  def current_api_user
    return @current_api_user if defined?(@current_api_user)
    # fast-mcp's RackTransport builds `headers` from Rack env HTTP_* keys, lowercased
    # and dasherized (e.g. HTTP_AUTHORIZATION -> "authorization") — confirmed by
    # reading lib/mcp/transports/rack_transport.rb#process_json_request_with_server.
    token = headers["authorization"]&.delete_prefix("Bearer ")
    api_key = ApiKey.authenticate(token)
    user = api_key && User.find(api_key.owner_id)
    @current_api_user = user&.active? ? user : nil
  end

  # Shared owner-scoped lookup for the repository tools (mirrors
  # Api::V1::RepositoriesController#set_repository).
  def find_owned_repository(id)
    repository = Repository.find(id)
    raise "Repository not found" if repository.nil? || repository.owner_id != current_api_user._id
    repository
  end
end
