# Mirrors Api::V1::CredentialsController#create.
class CreateCredentialTool < ApplicationTool
  tool_name "create_credential"
  description "Create a new git credential (a PAT/HTTPS token, or an SSH private key)"

  input_schema(
    properties: {
      name: { type: "string", minLength: 1, description: "Credential name" },
      auth_type: { type: "string", minLength: 1, enum: [ "pat", "ssh" ], description: "pat or ssh" },
      username: { type: [ "null", "string" ], description: "Username (for pat auth)" },
      token: { type: [ "null", "string" ], description: "PAT/HTTPS token (required when auth_type is pat)" },
      private_key: { type: [ "null", "string" ], description: "SSH private key (required when auth_type is ssh)" }
    },
    required: [ "name", "auth_type" ]
  )

  def call(name:, auth_type:, username: nil, token: nil, private_key: nil)
    credential = Credential.new(owner_id: current_api_user._id, name: name, auth_type: auth_type, username: username)
    apply_credential_secret(credential, token: token, private_key: private_key)
    raise "Secret is required" if credential.secret.blank?
    raise credential.errors.full_messages.to_sentence unless credential.errors.empty? && credential.save

    JSON.generate(credential.public_attributes)
  end
end
