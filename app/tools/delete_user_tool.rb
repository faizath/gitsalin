# Mirrors Api::V1::UsersController#destroy, reusing UserDeletion's guards
# (can't delete yourself, can't delete the last admin) and cascade.
class DeleteUserTool < AdminTool
  tool_name "delete_user"
  description "Delete a user and everything they own (admin only)"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "User id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    user = find_user(id)
    result = UserDeletion.call(user, actor: current_api_user)
    raise result.error unless result.ok?

    AuditEvent.record(actor: current_api_user, action: "user.deleted", target: user._id)
    JSON.generate({ "deleted" => true, "id" => id })
  end
end
