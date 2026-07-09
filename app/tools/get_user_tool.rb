# Mirrors Api::V1::UsersController#show.
class GetUserTool < AdminTool
  tool_name "get_user"
  description "Get a single user by id (admin only)"

  arguments do
    required(:id).filled(:string).description("User id")
  end

  def call(id:)
    JSON.generate(find_user(id).public_attributes)
  end
end
