# Mirrors Api::V1::RepositoriesController#index.
class ListRepositoriesTool < ApplicationTool
  tool_name "list_repositories"
  description "List the caller's repositories (paginated, optionally filtered by a search " \
              "query matched against repository name, source remote, and destination remotes)"

  input_schema(
    properties: {
      q: { type: [ "null", "string" ], description: "Search text matched against name, source, and destination (name/URL)" },
      limit: { type: [ "null", "integer" ], description: "Max results, default 25, max 100" },
      skip: { type: [ "null", "integer" ], description: "Number of results to skip, default 0" }
    }
  )

  def call(q: nil, limit: nil, skip: nil)
    page = Repository.for_owner_page(current_api_user._id, q: q, limit: limit || 25, skip: skip || 0)
    JSON.generate({
      repositories: page[:repositories].map(&:public_attributes),
      has_more: page[:has_more], limit: page[:limit], skip: page[:skip],
    })
  end
end
