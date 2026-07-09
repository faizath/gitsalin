# Mirrors Api::V1::RepositoriesController#index.
class ListRepositoriesTool < ApplicationTool
  tool_name "list_repositories"
  description "List the caller's repositories"

  def call
    JSON.generate(Repository.for_owner(current_api_user._id).map(&:public_attributes))
  end
end
