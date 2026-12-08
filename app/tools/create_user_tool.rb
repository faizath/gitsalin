# Mirrors Api::V1::UsersController#create.
class CreateUserTool < AdminTool
  tool_name "create_user"
  description "Create a new user (admin only)"

  input_schema(
    properties: {
      email: { type: "string", minLength: 1, description: "Email address" },
      password: { type: "string", minLength: 1, description: "Password" },
      role: { type: "string", minLength: 1, description: "Role: admin or user (default user)" }
    },
    required: [ "email", "password" ]
  )

  def call(email:, password:, role: nil)
    user = User.new(email: email, password: password, password_confirmation: password,
                     role: role.to_s.presence || "user")
    raise user.errors.full_messages.to_sentence unless user.save

    AuditEvent.record(actor: current_api_user, action: "user.created_via_api", target: user._id)
    JSON.generate(user.public_attributes)
  end
end
