# Mirrors Api::V1::RepositoriesController#create.
class CreateRepositoryTool < ApplicationTool
  tool_name "create_repository"
  description "Create a new repository owned by the caller"

  input_schema(
    properties: {
      name: { type: "string", minLength: 1, description: "Repository name" },
      description: { type: [ "null", "string" ], description: "Repository description" },
      webhook_signature_required: { type: [ "null", "boolean" ], description: "Require a signed webhook (default true)" },
      sync_mode: { type: "string", minLength: 1, description: "\"additive\" (default) never deletes destination refs; \"exact\" force-pushes and deletes destination branches/tags missing from the source" },
      confirm_name: { type: [ "null", "string" ], description: "Repository name, required to turn exact mode on" }
    },
    required: [ "name" ]
  )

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
