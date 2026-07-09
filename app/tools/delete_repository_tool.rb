# Mirrors Api::V1::RepositoriesController#destroy.
class DeleteRepositoryTool < ApplicationTool
  tool_name "delete_repository"
  description "Delete a repository and everything attached to it (remotes, sync jobs, cache)"

  arguments do
    required(:id).filled(:string).description("Repository id")
  end

  def call(id:)
    RepositoryPurge.call(find_owned_repository(id))
    JSON.generate({ "deleted" => true, "id" => id })
  end
end
