# Streamable HTTP MCP transport (single POST -> JSON response) at /api/mcp-http, for
# clients like Codex that don't speak the SSE dual-endpoint transport fast-mcp mounts
# at /mcp/sse+/mcp/messages. A fresh Server per request (not the shared SSE one)
# avoids racing concurrent Puma threads over a single mutable `.transport`
# attribute — cheap since our tools are stateless (auth is per-request via ApiKey).
class McpHttpController < ActionController::Base
  skip_forgery_protection

  def receive
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    api_key = ApiKey.authenticate(token)
    user = api_key && User.find(api_key.owner_id)
    return head(:unauthorized) unless user&.active?

    server = FastMcp::Server.new(name: "gitsalin", version: "1.0.0")
    server.register_tools(*Mcp.tools_for(user))
    transport = McpCapturingTransport.new
    server.transport = transport

    server.handle_request(request.raw_post, headers: Mcp.extract_headers(request))

    transport.message ? render(json: transport.message) : head(:no_content)
  end
end
