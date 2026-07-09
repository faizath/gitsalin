# Minimal FastMcp transport that captures the single JSON-RPC response instead of
# pushing it to a persistent SSE connection. Lets McpHttpController reuse
# FastMcp::Server#handle_request's real dispatch logic to implement the Streamable
# HTTP transport (single POST -> JSON response) that fast-mcp 1.6.0 doesn't ship
# (it only provides the legacy SSE dual-endpoint transport at /mcp/sse+/mcp/messages).
class McpCapturingTransport
  attr_reader :message

  def send_message(message)
    @message = message
  end
end
