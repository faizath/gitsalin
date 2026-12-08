# MCP (Model Context Protocol) server, exposing the dev API (repositories, credentials,
# and users for admins) as LLM tools over the official Ruby SDK's Streamable HTTP
# transport. McpController serves it at /mcp and /api/mcp-http; auth is per request
# via ApiKey, the same bearer tokens as /api/v1.
require "mcp"

module Mcp
  SERVER_NAME = "gitsalin".freeze
  SERVER_VERSION = "1.0.0".freeze

  # Leaf classes only: descendants also includes the abstract AdminTool base.
  def self.concrete_tools
    Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/tools").to_s)
    ApplicationTool.descendants.select { |t| t.descendants.empty? }.sort_by(&:name_value)
  end

  # Admin tools (user management) are left out entirely for non-admin keys, on top
  # of AdminTool#authorized?.
  def self.tools_for(user)
    return [] unless user&.active?
    user.admin? ? concrete_tools : concrete_tools.reject { |t| t.ancestors.include?(AdminTool) }
  end

  # A stateless transport per request: the tool list and server context depend on
  # the caller, and nothing has to survive between requests. The SDK serves both
  # protocol eras on it: initialize-based clients (2025-11-25 and older) and
  # 2026-07-28 clients that send the version in each request.
  def self.transport_for(user)
    server = MCP::Server.new(
      name: SERVER_NAME,
      version: SERVER_VERSION,
      tools: tools_for(user),
      server_context: { user: user },
      # The tool list differs per API key, so no shared cache may reuse it.
      cache_scope: "private",
    )
    MCP::Server::Transports::StreamableHTTPTransport.new(
      server,
      stateless: true,
      enable_json_response: true,
      serve_subscriptions_listen: false,
      allowed_hosts: [ base_uri.host ],
      allowed_origins: [ base_origin ],
    )
  end

  def self.base_uri
    URI(Gitsalin.config.base_url)
  end

  def self.base_origin
    uri = base_uri
    default_port = uri.scheme == "https" ? 443 : 80
    uri.port == default_port ? "#{uri.scheme}://#{uri.host}" : "#{uri.scheme}://#{uri.host}:#{uri.port}"
  end
end
