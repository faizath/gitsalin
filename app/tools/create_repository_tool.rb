# Mirrors Api::V1::RepositoriesController#create.
class CreateRepositoryTool < ApplicationTool
  tool_name "create_repository"
  description "Create a new repository owned by the caller"

  arguments do
    required(:name).filled(:string).description("Repository name")
    optional(:description).maybe(:string).description("Repository description")
    optional(:webhook_signature_required).maybe(:bool).description("Require a signed webhook (default true)")
  end

  def call(name:, description: nil, webhook_signature_required: nil)
    repository = Repository.new(
      owner_id: current_api_user._id,
      name: name,
      description: description,
      webhook_signature_required: webhook_signature_required,
    )
    raise repository.errors.full_messages.to_sentence unless repository.save
    JSON.generate(repository.public_attributes)
  end
end
