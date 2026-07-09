# MCP (Model Context Protocol) server, exposing the dev API (repositories, credentials,
# and users for admins) as LLM tools, on two transports:
#   - /mcp/sse + /mcp/messages — the SSE transport fast-mcp ships (Claude Code, Claude
#     Desktop, Cursor all support this).
#   - /api/mcp-http — a hand-rolled Streamable HTTP transport (McpHttpController) for
#     clients like Codex that don't speak SSE; see app/controllers/mcp_http_controller.rb
#     and app/services/mcp_capturing_transport.rb for why fast-mcp 1.6.0 needed help here.
#     Deliberately not under /mcp* — RackTransport intercepts any path.start_with?("/mcp").
# Auth on both is per-request via ApiKey — the same bearer tokens used by /api/v1 — not
# fast-mcp's built-in single static auth_token, since gitsalin is multi-tenant.
require "fast_mcp"

# Single source of truth for "which tools does this user get," shared by both
# transports so they can't drift apart on this logic (we already found and fixed two
# subtle bugs here: FastMcp::Tool#tags not inheriting to subclasses, and
# ApplicationTool.descendants including the abstract AdminTool base itself).
module Mcp
  def self.concrete_tools
    # Only leaf classes are real tools — descendants also includes the abstract
    # AdminTool base itself, which has no `call` implementation.
    ApplicationTool.descendants.select { |t| t.descendants.empty? }
  end

  def self.tools_for(user)
    return [] unless user&.active?
    user.admin? ? concrete_tools : concrete_tools.reject { |t| t.ancestors.include?(AdminTool) }
  end

  # Same lowercase-dashed, HTTP_-stripped shape fast-mcp's own RackTransport builds
  # (lib/mcp/transports/rack_transport.rb#process_json_request_with_server) — tools
  # read `headers["authorization"]`, so both transports must match it exactly.
  def self.extract_headers(request)
    request.env.select { |k, _| k.start_with?("HTTP_") }
           .transform_keys { |k| k.sub("HTTP_", "").downcase.tr("_", "-") }
  end
end

FastMcp.mount_in_rails(
  Rails.application,
  name: "gitsalin",
  version: "1.0.0",
  path_prefix: "/mcp",
  allowed_origins: [URI(Gitsalin.config.base_url).host, "localhost", "127.0.0.1"],
) do |server|
  Rails.application.config.after_initialize do
    server.register_tools(*Mcp.concrete_tools)

    # Admin tools (user management) are hidden entirely from non-admin keys, in
    # addition to each AdminTool subclass's own `authorize` check.
    server.filter_tools do |request, tools|
      token = request.get_header("HTTP_AUTHORIZATION")&.delete_prefix("Bearer ")
      api_key = ApiKey.authenticate(token)
      user = api_key && User.find(api_key.owner_id)

      Mcp.tools_for(user) & tools
    end
  end
end
