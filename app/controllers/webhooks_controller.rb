# Inbound webhook endpoint (PRD/01 FR-040). Addressed by an opaque per-repo
# token; the raw body is HMAC-verified before any sync is enqueued. Fast-ack: persist a
# queued job and return 202 without doing git work.
class WebhooksController < ActionController::Base
  # This is a machine-to-machine endpoint: no session, no CSRF.
  skip_forgery_protection

  def receive
    repository = Repository.find_by_webhook_token(params[:token])
    return head(:not_found) if repository.nil?

    raw = request.raw_post
    if repository.webhook_signature_required? && !valid_signature?(repository, raw)
      AuditEvent.record(action: "webhook.signature_failed", target: repository._id,
                        owner_id: repository.owner_id, request: request)
      return head(:unauthorized)
    end

    unless push_event?(raw)
      return render(json: { status: "ignored" }, status: :ok)
    end

    job = SyncRunJob.enqueue(repository, trigger: "webhook")
    render json: { status: "queued", job_id: job._id, repository: repository.name },
           status: :accepted
  end

  private

  # Accept GitHub's X-Hub-Signature-256 or the generic X-Gitsalin-Signature, both
  # HMAC-SHA256 over the raw body with the per-repo secret, compared in constant time.
  def valid_signature?(repository, raw)
    secret = repository.webhook_secret.to_s
    return false if secret.empty?
    provided = request.headers["X-Hub-Signature-256"] ||
               request.headers["X-Gitsalin-Signature"]
    return false if provided.blank?

    expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, raw)
    ActiveSupport::SecurityUtils.secure_compare(expected, provided)
  end

  # A push/ref-change event triggers a sync; ping/other events are acknowledged only.
  def push_event?(raw)
    event = request.headers["X-GitHub-Event"]
    return false if event == "ping"
    body = JSON.parse(raw) rescue {}
    return true if body["ref"].present?         # generic + github push carry a ref
    return true if body["event"].to_s == "push"
    event == "push"
  end
end
