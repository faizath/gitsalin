# Credential vault: create PAT/HTTPS tokens or SSH deploy keys (PRD/01 FR-022/023/026).
# Secrets are write-only in the UI; only fingerprints/public keys are ever redisplayed.
class CredentialsController < ApplicationController
  before_action :set_credential, only: %i[edit update destroy]

  def index
    @credentials = Credential.for_owner(current_user._id)
  end

  def new
    @credential = Credential.new(auth_type: params[:auth_type] || "pat")
  end

  def create
    @credential = Credential.new(
      owner_id: current_user._id,
      name: params.dig(:credential, :name),
      auth_type: params.dig(:credential, :auth_type),
      username: params.dig(:credential, :username),
    )

    if @credential.ssh?
      apply_ssh_key(params.dig(:credential, :private_key))
    else
      @credential.secret = params.dig(:credential, :token)
    end

    if @credential.secret.present? && @credential.save
      AuditEvent.record(actor: current_user, action: "credential.created", target: @credential._id, request: request)
      redirect_to credentials_path, notice: "Credential saved."
    else
      flash.now[:alert] = (@credential.errors.full_messages + ["Secret is required"]).uniq.to_sentence
      render :new, status: :unprocessable_entity
    end
  end

  # Generate an SSH keypair server-side; returns the PUBLIC key for the user to add
  # to their remote host. The private key is stored encrypted (PRD/01 FR-023).
  def generate_ssh
    priv, pub, fingerprint = SshKeygen.generate(comment: "gitsalin")
    @credential = Credential.new(
      owner_id: current_user._id,
      name: params[:name].presence || "ssh-key-#{Time.now.utc.strftime('%Y%m%d')}",
      auth_type: "ssh",
      ssh_public_key: pub,
      fingerprint: fingerprint,
      secret: priv,
    )
    if @credential.save
      AuditEvent.record(actor: current_user, action: "credential.created", target: @credential._id, request: request)
      redirect_to credentials_path, notice: "SSH key generated. Add this public key to your remote:\n#{pub}"
    else
      redirect_to new_credential_path(auth_type: "ssh"), alert: @credential.errors.full_messages.to_sentence
    end
  end

  def edit; end

  # Rename/re-username a credential and optionally rotate its secret. The secret is
  # only replaced when a new value is supplied — a blank token/key keeps the existing
  # one (find already decrypted it, and save re-encrypts it unchanged). auth_type is
  # immutable here (changing type is out of scope).
  def update
    @credential.name = params.dig(:credential, :name)
    @credential.username = params.dig(:credential, :username)

    if @credential.ssh?
      new_key = params.dig(:credential, :private_key)
      apply_ssh_key(new_key) if new_key.present?
    else
      token = params.dig(:credential, :token)
      @credential.secret = token if token.present?
    end

    if @credential.errors.empty? && @credential.save
      AuditEvent.record(actor: current_user, action: "credential.updated", target: @credential._id, request: request)
      redirect_to credentials_path, notice: "Credential updated."
    else
      flash.now[:alert] = @credential.errors.full_messages.to_sentence.presence || "Update failed."
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if Remote.for_owner(current_user._id, { "credential_id" => @credential._id }).any?
      redirect_to credentials_path, alert: "Credential is still used by a remote." and return
    end
    @credential.destroy
    redirect_to credentials_path, notice: "Credential deleted."
  end

  private

  def apply_ssh_key(private_key)
    return if private_key.blank?
    @credential.secret = private_key
    pub, fp = SshKeygen.public_key_from_private(private_key)
    @credential.ssh_public_key = pub
    @credential.fingerprint = fp
  rescue SshKeygen::Error => e
    @credential.errors.add(:base, "Invalid SSH private key: #{e.message}")
  end

  def set_credential
    @credential = Credential.find(params[:id])
    redirect_to credentials_path, alert: "Not found." if @credential.nil? || @credential.owner_id != current_user._id
  end
end
