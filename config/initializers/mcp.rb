# MCP (Model Context Protocol) server at /mcp, exposing the dev API (repositories,
# and users for admins) as LLM tools. Auth is per-request via ApiKey — the same
# bearer tokens used by /api/v1 — not fast-mcp's built-in single static auth_token,
# since gitsalin is multi-tenant (see app/tools/application_tool.rb).
require "fast_mcp"

FastMcp.mount_in_rails(
  Rails.application,
  name: "gitsalin",
  version: "1.0.0",
  path_prefix: "/mcp",
  allowed_origins: [URI(Gitsalin.config.base_url).host, "localhost", "127.0.0.1"],
) do |server|
  Rails.application.config.after_initialize do
    # Only leaf classes are real tools — ApplicationTool.descendants also includes
    # the abstract AdminTool base itself, which has no `call` implementation.
    concrete_tools = ApplicationTool.descendants.select { |t| t.descendants.empty? }
    server.register_tools(*concrete_tools)

    # Admin tools (user management) are hidden entirely from non-admin keys, in
    # addition to each AdminTool subclass's own `authorize` check. Checked via
    # ancestry rather than FastMcp::Tool#tags: `tags` stores into a class-level
    # ivar that (confirmed by reading lib/mcp/tool.rb) is NOT inherited by
    # subclasses, so `tags :admin` on AdminTool itself doesn't propagate to
    # ListUsersTool etc. — ancestry is unaffected by that quirk.
    server.filter_tools do |request, tools|
      token = request.get_header("HTTP_AUTHORIZATION")&.delete_prefix("Bearer ")
      api_key = ApiKey.authenticate(token)
      user = api_key && User.find(api_key.owner_id)
      next [] unless user&.active?

      user.admin? ? tools : tools.reject { |t| t.ancestors.include?(AdminTool) }
    end
  end
end
