# Mirrors Api::V1::RepositoriesController#update — only touches fields the
# caller actually supplied (name/description/webhook_signature_required/sync_mode).
class UpdateRepositoryTool < ApplicationTool
  tool_name "update_repository"
  description "Update a repository's name, description, webhook signature requirement, or sync mode"

  arguments do
    required(:id).filled(:string).description("Repository id")
    optional(:name).filled(:string).description("New name")
    optional(:description).maybe(:string).description("New description")
    optional(:webhook_signature_required).maybe(:bool).description("Require a signed webhook")
    optional(:sync_mode).filled(:string).description(
      "\"additive\" (default) never deletes destination refs; \"exact\" force-pushes and deletes " \
      "destination branches/tags missing from the source"
    )
    optional(:confirm_name).maybe(:string).description("Repository name, required to turn exact mode on")
  end

  def call(id:, **attrs)
    repository = find_owned_repository(id)
    repository.name = attrs[:name] if attrs.key?(:name)
    repository.description = attrs[:description] if attrs.key?(:description)
    repository.webhook_signature_required = attrs[:webhook_signature_required] if attrs.key?(:webhook_signature_required)
    previous_mode = repository.sync_mode
    if attrs.key?(:sync_mode) && (error = repository.change_sync_mode(attrs[:sync_mode], confirm_name: attrs[:confirm_name]))
      raise error
    end
    raise repository.errors.full_messages.to_sentence unless repository.save
    repository.audit_sync_mode_change(previous_mode, actor: current_api_user)
    JSON.generate(repository.public_attributes)
  end
end
