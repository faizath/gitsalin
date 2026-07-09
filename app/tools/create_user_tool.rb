# Mirrors Api::V1::UsersController#create.
class CreateUserTool < AdminTool
  tool_name "create_user"
  description "Create a new user (admin only)"

  arguments do
    required(:email).filled(:string).description("Email address")
    required(:password).filled(:string).description("Password")
    optional(:role).filled(:string).description("Role: admin or user (default user)")
  end

  def call(email:, password:, role: nil)
    user = User.new(email: email, password: password, password_confirmation: password,
                     role: role.to_s.presence || "user")
    raise user.errors.full_messages.to_sentence unless user.save

    AuditEvent.record(actor: current_api_user, action: "user.created_via_api", target: user._id)
    JSON.generate(user.public_attributes)
  end
end
