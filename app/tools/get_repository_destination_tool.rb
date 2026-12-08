# Mirrors Api::V1::DestinationsController#show.
class GetRepositoryDestinationTool < ApplicationTool
  tool_name "get_repository_destination"
  description "Get a single sync destination for a repository, by repository id and destination id"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      id: { type: "string", minLength: 1, description: "Destination (remote) id" }
    },
    required: [ "repository_id", "id" ]
  )

  def call(repository_id:, id:)
    JSON.generate(find_owned_destination(repository_id, id).public_attributes)
  end
end
