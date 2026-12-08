# Base for user-management tools. Mcp.tools_for leaves these out of a non-admin key's
# tool list entirely; the authorized? check here is the second line of defense
# (mirrors Api::V1::BaseController#require_admin_key!).
class AdminTool < ApplicationTool
  def authorized?
    super && current_api_user.admin?
  end

  private

  # Shared lookup for the user-management tools (mirrors Api::V1::UsersController#set_user).
  def find_user(id)
    user = User.find(id)
    raise "User not found" if user.nil?
    user
  end
end
