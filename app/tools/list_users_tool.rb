# Mirrors Api::V1::UsersController#index.
class ListUsersTool < AdminTool
  tool_name "list_users"
  description "List all users (admin only)"

  def call
    JSON.generate(User.recent.map(&:public_attributes))
  end
end
