# Mirrors Api::V1::UsersController#update, including its self-protection guards
# (can't remove your own admin role, can't disable your own account).
class UpdateUserTool < AdminTool
  tool_name "update_user"
  description "Update a user's role or status (admin only)"

  arguments do
    required(:id).filled(:string).description("User id")
    optional(:role).filled(:string).description("New role: admin or user")
    optional(:status).filled(:string).description("New status: active or disabled")
  end

  def call(id:, **attrs)
    user = find_user(id)

    if attrs.key?(:role) && user._id == current_api_user._id && attrs[:role] != "admin"
      raise "You can't remove your own admin role."
    end
    if attrs.key?(:status) && user._id == current_api_user._id && attrs[:status] != "active"
      raise "You can't disable your own account."
    end

    user.role = attrs[:role] if attrs.key?(:role)
    user.status = attrs[:status] if attrs.key?(:status)
    raise user.errors.full_messages.to_sentence unless user.save

    AuditEvent.record(actor: current_api_user, action: "user.updated_via_api", target: user._id)
    JSON.generate(user.public_attributes)
  end
end
