# Mirrors Api::V1::DestinationsController#destroy.
class DeleteRepositoryDestinationTool < ApplicationTool
  tool_name "delete_repository_destination"
  description "Remove a sync destination (mirror target) from a repository. Only stops " \
              "gitsalin from mirroring to it; does not delete the repo on the destination host."

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      id: { type: "string", minLength: 1, description: "Destination (remote) id" }
    },
    required: [ "repository_id", "id" ]
  )

  def call(repository_id:, id:)
    repository = find_owned_repository(repository_id)
    destination = find_owned_destination(repository_id, id)

    destination.destroy
    repository.destination_remote_ids -= [destination._id]
    repository.save

    JSON.generate({ "deleted" => true, "id" => id })
  end
end
