# Mirrors Api::V1::CredentialsController#update — only touches fields the
# caller actually supplied; a blank/omitted secret leaves the existing one alone.
class UpdateCredentialTool < ApplicationTool
  tool_name "update_credential"
  description "Rename a credential, change its username, or rotate its secret"

  input_schema(
    properties: {
      id: { type: "string", minLength: 1, description: "Credential id" },
      name: { type: "string", minLength: 1, description: "New name" },
      username: { type: [ "null", "string" ], description: "New username" },
      token: { type: [ "null", "string" ], description: "New PAT token (pat credentials only)" },
      private_key: { type: [ "null", "string" ], description: "New SSH private key (ssh credentials only)" }
    },
    required: [ "id" ]
  )

  def call(id:, **attrs)
    credential = find_owned_credential(id)
    credential.name = attrs[:name] if attrs.key?(:name)
    credential.username = attrs[:username] if attrs.key?(:username)
    apply_credential_secret(credential, token: attrs[:token], private_key: attrs[:private_key]) if attrs.key?(:token) || attrs.key?(:private_key)

    raise credential.errors.full_messages.to_sentence unless credential.errors.empty? && credential.save
    JSON.generate(credential.public_attributes)
  end
end
