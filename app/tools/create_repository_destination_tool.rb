# Mirrors Api::V1::DestinationsController#create.
class CreateRepositoryDestinationTool < ApplicationTool
  tool_name "create_repository_destination"
  description "Add another sync destination (mirror target) to an existing repository"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      url: { type: "string", minLength: 1, description: "Destination git URL to mirror to" },
      name: { type: [ "null", "string" ], description: "Destination name (default \"destination\")" },
      credential_id: { type: [ "null", "string" ], description: "Credential id to authenticate to the destination" }
    },
    required: [ "repository_id", "url" ]
  )

  def call(repository_id:, url:, name: nil, credential_id: nil)
    repository = find_owned_repository(repository_id)
    find_owned_credential(credential_id) if credential_id.present?

    destination = Remote.new(
      owner_id: current_api_user._id, repository_id: repository._id, role: "destination",
      name: name.presence || "destination", url: url, credential_id: credential_id.presence,
    )
    raise destination.errors.full_messages.to_sentence unless destination.save

    repository.destination_remote_ids = (repository.destination_remote_ids + [destination._id]).uniq
    repository.save

    JSON.generate(destination.public_attributes)
  end
end
