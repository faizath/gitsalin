# Mirrors Api::V1::DestinationsController#show.
class GetRepositoryDestinationTool < ApplicationTool
  tool_name "get_repository_destination"
  description "Get a single sync destination for a repository, by repository id and destination id"

  arguments do
    required(:repository_id).filled(:string).description("Repository id")
    required(:id).filled(:string).description("Destination (remote) id")
  end

  def call(repository_id:, id:)
    JSON.generate(find_owned_destination(repository_id, id).public_attributes)
  end
end
