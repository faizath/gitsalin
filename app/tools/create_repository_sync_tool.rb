# Mirrors Api::V1::RepositorySyncsController#create.
class CreateRepositorySyncTool < ApplicationTool
  tool_name "create_repository_sync"
  description "Create a repository with its source and first destination remote in one call, " \
              "returning the webhook URL and secret to configure on the source host"

  arguments do
    required(:name).filled(:string).description("Repository name")
    optional(:description).maybe(:string).description("Repository description")
    optional(:webhook_signature_required).maybe(:bool).description("Require a signed webhook (default true)")
    required(:source_url).filled(:string).description("Source git URL to mirror from")
    optional(:source_credential_id).maybe(:string).description("Credential id to authenticate to the source")
    required(:destination_url).filled(:string).description("First destination git URL to mirror to")
    optional(:destination_name).maybe(:string).description("Destination name (default \"destination\")")
    optional(:destination_credential_id).maybe(:string).description("Credential id to authenticate to the destination")
    optional(:sync_mode).filled(:string).description(
      "\"additive\" (default) never deletes destination refs; \"exact\" force-pushes and deletes " \
      "destination branches/tags missing from the source"
    )
    optional(:confirm_name).maybe(:string).description("Repository name, required to turn exact mode on")
  end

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
