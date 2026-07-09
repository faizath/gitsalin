# Mirrors Api::V1::RepositoriesController#update — only touches fields the
# caller actually supplied (name/description/webhook_signature_required).
class UpdateRepositoryTool < ApplicationTool
  tool_name "update_repository"
  description "Update a repository's name, description, or webhook signature requirement"

  arguments do
    required(:id).filled(:string).description("Repository id")
    optional(:name).filled(:string).description("New name")
    optional(:description).maybe(:string).description("New description")
    optional(:webhook_signature_required).maybe(:bool).description("Require a signed webhook")
  end

  def call(id:, **attrs)
    repository = find_owned_repository(id)
    repository.name = attrs[:name] if attrs.key?(:name)
    repository.description = attrs[:description] if attrs.key?(:description)
    repository.webhook_signature_required = attrs[:webhook_signature_required] if attrs.key?(:webhook_signature_required)
    raise repository.errors.full_messages.to_sentence unless repository.save
    JSON.generate(repository.public_attributes)
  end
end
