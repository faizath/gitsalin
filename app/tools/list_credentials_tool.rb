# Mirrors Api::V1::CredentialsController#index.
class ListCredentialsTool < ApplicationTool
  tool_name "list_credentials"
  description "List the caller's git credentials (secrets never included)"

  def call
    JSON.generate(Credential.for_owner(current_api_user._id).map(&:public_attributes))
  end
end
