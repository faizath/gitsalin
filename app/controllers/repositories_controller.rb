# Repository management + manual sync (PRD/01 FR-010/011/041, PRD/08 §4/§5).
class RepositoriesController < ApplicationController
  before_action :set_repository, only: %i[show edit update destroy sync regenerate_webhook_secret]

  def index
    redirect_to dashboard_path
  end

  def new
    @repository = Repository.new
    @credentials = Credential.for_owner(current_user._id)
  end

  def create
    @repository = Repository.new(owner_id: current_user._id,
                                 name: params.dig(:repository, :name),
                                 description: params.dig(:repository, :description),
                                 webhook_signature_required: webhook_signature_required_param)
    unless @repository.save
      @credentials = Credential.for_owner(current_user._id)
      flash.now[:alert] = @repository.errors.full_messages.to_sentence
      return render :new, status: :unprocessable_entity
    end

    # Source remote (required)
    source = Remote.new(owner_id: current_user._id, repository_id: @repository._id, role: "source",
                        name: "source", url: params.dig(:repository, :source_url),
                        credential_id: presence(params.dig(:repository, :source_credential_id)))
    source.save
    @repository.source_remote_id = source._id

    # Optional first destination
    if params.dig(:repository, :destination_url).present?
      add_destination(params.dig(:repository, :destination_url),
                      params.dig(:repository, :destination_credential_id),
                      params.dig(:repository, :destination_name))
    end
    @repository.save

    AuditEvent.record(actor: current_user, action: "repository.created", target: @repository._id, request: request)
    redirect_to repository_path(@repository._id), notice: "Repository created."
  end

  def show
    @source = @repository.source_remote
    @destinations = @repository.destinations
    @credentials = Credential.for_owner(current_user._id)
    @jobs = SyncJob.for_repository(@repository._id, limit: 25)
  end

  def edit
    @credentials = Credential.for_owner(current_user._id)
  end

  def update
    @repository.name = params.dig(:repository, :name)
    @repository.description = params.dig(:repository, :description)
    @repository.webhook_signature_required = webhook_signature_required_param(default: @repository.webhook_signature_required?)
    merge_sync_config
    previous_mode = @repository.sync_mode
    if (mode = params.dig(:repository, :sync_mode)).present? &&
       (error = @repository.change_sync_mode(mode, confirm_name: params.dig(:repository, :confirm_name)))
      @repository.errors.add(:base, error)
    end
    if @repository.errors.empty? && @repository.save
      @repository.audit_sync_mode_change(previous_mode, actor: current_user, request: request)
      redirect_to repository_path(@repository._id), notice: "Repository updated."
    else
      @credentials = Credential.for_owner(current_user._id)
      flash.now[:alert] = @repository.errors.full_messages.to_sentence
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    # Cascade: remotes, jobs, logs, and the cache clone (PRD/01 FR-011).
    RepositoryPurge.call(@repository)
    AuditEvent.record(actor: current_user, action: "repository.deleted", target: @repository._id, request: request)
    redirect_to dashboard_path, notice: "Repository deleted."
  end

  # Rotate the webhook HMAC secret; existing webhook configs must be updated with the new value.
  def regenerate_webhook_secret
    @repository.webhook_secret = SecureRandom.hex(32)
    @repository.save
    AuditEvent.record(actor: current_user, action: "repository.webhook_secret_rotated",
                      target: @repository._id, request: request)
    redirect_to repository_path(@repository._id),
                notice: "Webhook secret regenerated — update the secret in your GitHub/webhook config."
  end

  # Manual "Sync now" (PRD/01 FR-041)
  # Optionally limited to target_remote_ids, as the unsynced mirrors page does.
  def sync
    job = SyncRunJob.enqueue(@repository, trigger: "manual", target_remote_ids: params[:target_remote_ids].presence)
    AuditEvent.record(actor: current_user, action: "sync.triggered", target: @repository._id, request: request)
    redirect_back_or_to repository_path(@repository._id), notice: "Sync queued (job #{job._id})."
  rescue ArgumentError => e
    redirect_back_or_to repository_path(@repository._id), alert: e.message
  end

  private

  def add_destination(url, credential_id, name = nil)
    dest = Remote.new(owner_id: current_user._id, repository_id: @repository._id, role: "destination",
                      name: name.presence || "destination",
                      url: url, credential_id: presence(credential_id))
    if dest.save
      @repository.destination_remote_ids = (@repository.destination_remote_ids + [dest._id]).uniq
    else
      @repository.errors.add(:base, "Destination not added: #{dest.errors.full_messages.to_sentence}")
    end
  end

  def merge_sync_config
    cfg = @repository.sync_config
    if params.dig(:repository, :allow_non_fast_forward)
      cfg["allow_non_fast_forward"] = params.dig(:repository, :allow_non_fast_forward) == "1"
    end
    poll = params.dig(:repository, :poll_enabled)
    cfg["poll"]["enabled"] = poll == "1" unless poll.nil?
    if params.dig(:repository, :poll_interval_seconds).present?
      cfg["poll"]["interval_seconds"] = params.dig(:repository, :poll_interval_seconds).to_i
    end
    @repository.sync_config = cfg
  end

  def presence(val)
    val.presence
  end
  # Read the "require signed webhook" checkbox ("1"/"0"). When the field is absent
  # (e.g. an older form) fall back to the supplied default so behavior stays secure.
  def webhook_signature_required_param(default: true)
    val = params.dig(:repository, :webhook_signature_required)
    return default if val.nil?
    val == "1"
  end

  def set_repository
    @repository = Repository.find(params[:id])
    if @repository.nil? || @repository.owner_id != current_user._id
      redirect_to dashboard_path, alert: "Repository not found."
    end
  end
end
