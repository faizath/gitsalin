# Base for every MCP tool, on the official MCP Ruby SDK. McpController authenticates
# the API key (the same bearer tokens as /api/v1) and puts the user in the server
# context. The SDK calls the class-level `call`, which runs the tool's instance `call`
# on a fresh instance bound to that user, so tools share `current_api_user` and the
# owner-scoped lookups below.
class ApplicationTool < MCP::Tool
  # Errors whose message is written for the caller: tools `raise "Repository not
  # found"` (a bare RuntimeError), and ArgumentError covers bad keyword arguments.
  # Anything else may carry internals, so the caller gets a generic message.
  CALLER_VISIBLE_ERRORS = [ RuntimeError, ArgumentError ].freeze

  class << self
    def call(server_context:, **args)
      tool = new(server_context[:user])
      return error_response("Unauthorized") unless tool.authorized?

      text = tool.call(**args)
      MCP::Tool::Response.new([ { type: "text", text: text } ], structured_content: structured(text))
    rescue StandardError => e
      error_response(caller_message(e))
    end

    # list_/get_ tools only read, update_/delete_ overwrite or remove, create_ adds.
    # All of them act on gitsalin's own data only. A tool sets `annotations` itself
    # when its effect differs.
    def annotations_value
      super || default_annotations
    end

    private

    def default_annotations
      case name_value
      when /\A(list|get)_/
        MCP::Tool::Annotations.new(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)
      when /\Acreate_/
        MCP::Tool::Annotations.new(destructive_hint: false, open_world_hint: false)
      when /\A(update|delete)_/
        MCP::Tool::Annotations.new(destructive_hint: true, idempotent_hint: true, open_world_hint: false)
      end
    end

    # Older clients read the text block; newer ones can use the same object as
    # structuredContent.
    def structured(text)
      data = JSON.parse(text)
      data.is_a?(Hash) ? data : MCP::Tool::Response::NOT_GIVEN
    rescue JSON::ParserError
      MCP::Tool::Response::NOT_GIVEN
    end

    def caller_message(error)
      return error.message if CALLER_VISIBLE_ERRORS.any? { |klass| error.instance_of?(klass) }

      Rails.error.report(error, handled: true, context: { mcp_tool: name_value })
      "Internal error"
    end

    def error_response(message)
      MCP::Tool::Response.new([ { type: "text", text: "Error: #{message}" } ], error: true)
    end
  end

  def initialize(user)
    @current_api_user = user
  end

  def authorized?
    current_api_user&.active? || false
  end

  private

  attr_reader :current_api_user

  # Shared owner-scoped lookup for the repository tools (mirrors
  # Api::V1::RepositoriesController#set_repository).
  def find_owned_repository(id)
    repository = Repository.find(id)
    raise "Repository not found" if repository.nil? || repository.owner_id != current_api_user._id
    repository
  end

  # Shared owner-scoped lookup for the sync job tools (mirrors
  # Api::V1::SyncJobsController#set_job).
  def find_owned_job(repository_id, id)
    job = SyncJob.find_for_repository(find_owned_repository(repository_id), id)
    raise "Job not found" if job.nil?
    job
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
