# Mirrors Api::V1::DestinationsController#create.
class CreateRepositoryDestinationTool < ApplicationTool
  tool_name "create_repository_destination"
  description "Add another sync destination (mirror target) to an existing repository"

  arguments do
    required(:repository_id).filled(:string).description("Repository id")
    required(:url).filled(:string).description("Destination git URL to mirror to")
    optional(:name).maybe(:string).description("Destination name (default \"destination\")")
    optional(:credential_id).maybe(:string).description("Credential id to authenticate to the destination")
  end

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
