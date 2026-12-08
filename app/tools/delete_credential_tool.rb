# Mirrors Api::V1::CredentialsController#destroy — refuses to delete a
# credential still referenced by a remote.
class DeleteCredentialTool < ApplicationTool
  tool_name "delete_credential"
  description "Delete a credential (fails if a remote is still using it)"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "Credential id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    credential = find_owned_credential(id)
    if Remote.for_owner(current_api_user._id, { "credential_id" => credential._id }).any?
      raise "Credential is still used by a remote."
    end

    credential.destroy
    JSON.generate({ "deleted" => true, "id" => id })
  end
end
