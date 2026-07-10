# Mirrors Api::V1::RepositoriesController#index.
class ListRepositoriesTool < ApplicationTool
  tool_name "list_repositories"
  description "List the caller's repositories (paginated)"

  arguments do
    optional(:limit).maybe(:integer).description("Max results, default 25, max 100")
    optional(:skip).maybe(:integer).description("Number of results to skip, default 0")
  end

  def call(limit: nil, skip: nil)
    page = Repository.for_owner_page(current_api_user._id, limit: limit || 25, skip: skip || 0)
    JSON.generate({
      repositories: page[:repositories].map(&:public_attributes),
      has_more: page[:has_more], limit: page[:limit], skip: page[:skip],
    })
  end
end
