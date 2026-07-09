# Base for user-management tools. Tagged :admin so config/initializers/mcp.rb's
# filter_tools hides these entirely from non-admin keys; the authorize check here
# is the second line of defense (mirrors Api::V1::BaseController#require_admin_key!).
class AdminTool < ApplicationTool
  tags :admin

  authorize { current_api_user&.admin? }

  private

  # Shared lookup for the user-management tools (mirrors Api::V1::UsersController#set_user).
  def find_user(id)
    user = User.find(id)
    raise "User not found" if user.nil?
    user
  end
end
