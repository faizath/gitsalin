# Mirrors Api::V1::RepositoriesController#show.
class GetRepositoryTool < ApplicationTool
  tool_name "get_repository"
  description "Get a single repository owned by the caller, by id"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "Repository id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    JSON.generate(find_owned_repository(id).public_attributes)
  end
end
