# Mirrors Api::V1::RepositoriesController#show.
class GetRepositoryTool < ApplicationTool
  tool_name "get_repository"
  description "Get a single repository owned by the caller, by id"

  arguments do
    required(:id).filled(:string).description("Repository id")
  end

  def call(id:)
    JSON.generate(find_owned_repository(id).public_attributes)
  end
end
