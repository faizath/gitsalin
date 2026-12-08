# Mirrors Api::V1::CredentialsController#show.
class GetCredentialTool < ApplicationTool
  tool_name "get_credential"
  description "Get a single credential owned by the caller, by id (secret never included)"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "Credential id" }
    },
    required: [ "id" ]
  )

  def call(id:)
    JSON.generate(find_owned_credential(id).public_attributes)
  end
end
