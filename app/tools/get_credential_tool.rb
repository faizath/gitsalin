# Mirrors Api::V1::CredentialsController#show.
class GetCredentialTool < ApplicationTool
  tool_name "get_credential"
  description "Get a single credential owned by the caller, by id (secret never included)"

  arguments do
    required(:id).filled(:string).description("Credential id")
  end

  def call(id:)
    JSON.generate(find_owned_credential(id).public_attributes)
  end
end
