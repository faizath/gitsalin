# Mirrors Api::V1::UsersController#show.
class GetUserTool < AdminTool
  tool_name "get_user"
  description "Get a single user by id (admin only)"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "User id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    JSON.generate(find_user(id).public_attributes)
  end
end
