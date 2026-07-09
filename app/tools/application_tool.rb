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

  # Shared owner-scoped lookup for the credential tools (mirrors
  # Api::V1::CredentialsController#set_credential).
  def find_owned_credential(id)
    credential = Credential.find(id)
    raise "Credential not found" if credential.nil? || credential.owner_id != current_api_user._id
    credential
  end

  # Shared owner-scoped lookup for the destination (Remote, role: "destination")
  # tools. Mirrors Api::V1::DestinationsController#set_destination: checks both
  # repository ownership and that the remote actually belongs to that repository
  # and is a destination (not the source remote).
  def find_owned_destination(repository_id, id)
    repository = find_owned_repository(repository_id)
    remote = Remote.find(id)
    if remote.nil? || remote.repository_id != repository._id || !remote.destination?
      raise "Destination not found"
    end
    remote
  end

  # Mirrors Api::V1::CredentialsController#apply_secret: auth_type is immutable,
  # a blank/omitted secret leaves the existing one untouched.
  def apply_credential_secret(credential, token: nil, private_key: nil)
    if credential.ssh?
      return if private_key.blank?
      credential.secret = private_key
      pub, fp = SshKeygen.public_key_from_private(private_key)
      credential.ssh_public_key = pub
      credential.fingerprint = fp
    else
      credential.secret = token if token.present?
    end
  rescue SshKeygen::Error => e
    credential.errors.add(:base, "Invalid SSH private key: #{e.message}")
  end
end
