# API key management (dev API auth). Secrets are write-once in the UI: the
# plaintext token is only ever shown in the flash right after create/rotate,
# mirroring CredentialsController#generate_ssh's one-time private-key reveal.
class ApiKeysController < ApplicationController
  before_action :set_api_key, only: %i[destroy rotate]

  def index
    @api_keys = ApiKey.for_owner(current_user._id)
  end

  def create
    key, token = ApiKey.generate(owner_id: current_user._id, name: params.dig(:api_key, :name))
    if key._rev.present?
      AuditEvent.record(actor: current_user, action: "api_key.created", target: key._id, request: request)
      flash[:new_api_key_id] = key._id
      flash[:new_api_key_token] = token
      redirect_to api_keys_path, notice: "API key created — copy it below now, it won't be shown again."
    else
      redirect_to api_keys_path, alert: key.errors.full_messages.to_sentence.presence || "Could not create API key."
    end
  end

  def rotate
    token = @api_key.rotate!
    AuditEvent.record(actor: current_user, action: "api_key.rotated", target: @api_key._id, request: request)
    flash[:new_api_key_id] = @api_key._id
    flash[:new_api_key_token] = token
    redirect_to api_keys_path, notice: "API key rotated — copy the new value below now, the old key stopped working."
  end

  def destroy
    @api_key.destroy
    AuditEvent.record(actor: current_user, action: "api_key.deleted", target: @api_key._id, request: request)
    redirect_to api_keys_path, notice: "API key deleted."
  end

  private

  def set_api_key
    @api_key = ApiKey.find(params[:id])
    redirect_to api_keys_path, alert: "Not found." if @api_key.nil? || @api_key.owner_id != current_user._id
  end
end
