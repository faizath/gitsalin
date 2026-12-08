# Mirrors Api::V1::RepositoriesController#destroy.
class DeleteRepositoryTool < ApplicationTool
  tool_name "delete_repository"
  description "Delete a repository and everything attached to it (remotes, sync jobs, cache)"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "Repository id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    RepositoryPurge.call(find_owned_repository(id))
    JSON.generate({ "deleted" => true, "id" => id })
  end
end
