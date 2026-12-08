# Mirrors Api::V1::DestinationsController#index.
class ListRepositoryDestinationsTool < ApplicationTool
  tool_name "list_repository_destinations"
  description "List a repository's sync destinations (mirror targets), by repository id"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" }
    },
    required: [ "repository_id" ]
  )

  def call(repository_id:)
    JSON.generate(find_owned_repository(repository_id).destinations.map(&:public_attributes))
  end
end
