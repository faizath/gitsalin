# Delivers one notification (outbound webhook or email) for a finished sync job
# (PRD/05 §4). At-least-once with Sidekiq retries; a broken channel never affects syncs.
class NotifyJob
  include Sidekiq::Job
  sidekiq_options queue: "notifications", retry: 5

  def perform(channel_ref, sync_job_id)
    job = SyncJob.find(sync_job_id) or return
    repository = Repository.find(job.repository_id) or return
    payload = Sync::Notifier.payload(job, repository)

    if channel_ref.to_s.start_with?("user-email:")
      deliver_user_email(channel_ref.split(":", 2).last, job, repository)
    else
      channel = NotificationChannel.find(channel_ref) or return
      channel.kind == "email" ? deliver_channel_email(channel, payload) : deliver_webhook(channel, payload)
    end
  end

  private

  def deliver_webhook(channel, payload)
    url = channel.config["url"]
    return if url.blank?
    body = payload.to_json
    headers = {
      "Content-Type" => "application/json",
      "X-Gitsalin-Event" => payload["event"],
      "X-Gitsalin-Delivery" => SecureRandom.uuid,
    }
    if channel.signing_secret.present?
      headers["X-Gitsalin-Signature"] =
        "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", channel.signing_secret, body)
    end
    conn = Faraday.new { |f| f.adapter Faraday.default_adapter }
    resp = conn.post(url, format_body(channel, payload, body), headers)
    raise "webhook #{url} returned #{resp.status}" unless resp.success?
  end

  # Slack/Discord get a simple text message; generic gets the raw payload.
  def format_body(channel, payload, raw)
    case channel.config["format"]
    when "slack", "discord"
      { "text" => "gitsalin: #{payload.dig('repository', 'name')} sync #{payload['event']}" }.to_json
    else
      raw
    end
  end

  def deliver_channel_email(channel, payload)
    to = channel.config["email"]
    return if to.blank?
    SyncMailer.result(to, payload).deliver_now
  end

  def deliver_user_email(user_id, job, repository)
    user = User.find(user_id) or return
    SyncMailer.result(user.email, Sync::Notifier.payload(job, repository)).deliver_now
  end
end
