# Mirrors Api::V1::RepositorySyncsController#create.
class CreateRepositorySyncTool < ApplicationTool
  tool_name "create_repository_sync"
  description "Create a repository with its source and first destination remote in one call, " \
              "returning the webhook URL and secret to configure on the source host"

  input_schema(
    properties: {
      name: { type: "string", minLength: 1, description: "Repository name" },
      description: { type: [ "null", "string" ], description: "Repository description" },
      webhook_signature_required: { type: [ "null", "boolean" ], description: "Require a signed webhook (default true)" },
      source_url: { type: "string", minLength: 1, description: "Source git URL to mirror from" },
      source_credential_id: { type: [ "null", "string" ], description: "Credential id to authenticate to the source" },
      destination_url: { type: "string", minLength: 1, description: "First destination git URL to mirror to" },
      destination_name: { type: [ "null", "string" ], description: "Destination name (default \"destination\")" },
      destination_credential_id: { type: [ "null", "string" ], description: "Credential id to authenticate to the destination" },
      sync_mode: { type: "string", minLength: 1, description: "\"additive\" (default) never deletes destination refs; \"exact\" force-pushes and deletes destination branches/tags missing from the source" },
      confirm_name: { type: [ "null", "string" ], description: "Repository name, required to turn exact mode on" }
    },
    required: [ "name", "source_url", "destination_url" ]
  )

  def call(name:, source_url:, destination_url:, **attrs)
    result = RepositorySyncCreator.call(
      owner: current_api_user, name: name, source_url: source_url, destination_url: destination_url,
      description: attrs[:description], webhook_signature_required: attrs[:webhook_signature_required],
      source_credential_id: attrs[:source_credential_id],
      destination_credential_id: attrs[:destination_credential_id],
      destination_name: attrs[:destination_name],
      sync_mode: attrs[:sync_mode], confirm_name: attrs[:confirm_name],
    )
    raise result.error unless result.ok?
    JSON.generate(RepositorySyncCreator.present(result))
  end
end
