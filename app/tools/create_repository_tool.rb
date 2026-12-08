# Mirrors Api::V1::RepositoriesController#create.
class CreateRepositoryTool < ApplicationTool
  tool_name "create_repository"
  description "Create a new repository owned by the caller"

  arguments do
    required(:name).filled(:string).description("Repository name")
    optional(:description).maybe(:string).description("Repository description")
    optional(:webhook_signature_required).maybe(:bool).description("Require a signed webhook (default true)")
    optional(:sync_mode).filled(:string).description(
      "\"additive\" (default) never deletes destination refs; \"exact\" force-pushes and deletes " \
      "destination branches/tags missing from the source"
    )
    optional(:confirm_name).maybe(:string).description("Repository name, required to turn exact mode on")
  end

  def call(name:, description: nil, webhook_signature_required: nil, sync_mode: nil, confirm_name: nil)
    repository = Repository.new(
      owner_id: current_api_user._id,
      name: name,
      description: description,
      webhook_signature_required: webhook_signature_required,
    )
    if sync_mode && (error = repository.change_sync_mode(sync_mode, confirm_name: confirm_name))
      raise error
    end
    raise repository.errors.full_messages.to_sentence unless repository.save
    repository.audit_sync_mode_change("additive", actor: current_api_user)
    JSON.generate(repository.public_attributes)
  end
end
