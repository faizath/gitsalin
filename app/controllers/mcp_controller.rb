# MCP endpoint (Streamable HTTP, MCP 2026-07-28 and earlier). Authenticates the API key,
# then hands the request to a per-request SDK transport, which validates Host/Origin,
# routes the protocol era, and picks the status code.
class McpController < ActionController::Base
  skip_forgery_protection

  def handle
    user = authenticated_user
    unless user
      response.headers["WWW-Authenticate"] = 'Bearer realm="gitsalin"'
      return render(json: { error: "Unauthorized" }, status: :unauthorized)
    end

    status, headers, body = Mcp.transport_for(user).handle_request(request)
    headers.each { |name, value| response.headers[name] = value }
    self.status = status
    self.response_body = body
  end

  private

  def authenticated_user
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    api_key = ApiKey.authenticate(token)
    user = api_key && User.find(api_key.owner_id)
    user if user&.active?
  end
end
