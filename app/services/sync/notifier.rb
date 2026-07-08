# Fan-out sync results to the owner's notification channels (PRD/01 FR-060/061/034,
# PRD/05 §4). Runs after a job finishes; enqueues delivery jobs so a slow/broken
# channel never blocks or fails the sync itself (PRD/04 §6).
module Sync
  module Notifier
    module_function

    def dispatch(job, repository)
      event = job.status # success | partial | failed
      channels = NotificationChannel.for_owner(repository.owner_id).select do |ch|
        ch.enabled && ch.wants?(event) && ch.applies_to?(repository._id)
      end
      channels.each { |ch| NotifyJob.perform_async(ch._id, job._id) }

      # Email preference on the user (PRD/01 FR-034) independent of channels.
      user = User.find(repository.owner_id)
      if user && email_wanted?(user, event)
        NotifyJob.perform_async("user-email:#{user._id}", job._id)
      end
    rescue StandardError => e
      Rails.logger.warn("[gitsalin] notifier dispatch failed: #{e.class}: #{e.message}")
    end

    def email_wanted?(user, event)
      pref = user.notification_prefs.is_a?(Hash) ? user.notification_prefs["email"] : nil
      case pref
      when "always" then true
      when "on_failure" then %w[failed partial].include?(event)
      else false
      end
    end

    # Build the outbound payload (PRD/05 §4).
    def payload(job, repository)
      {
        "event" => "sync.#{job.status}",
        "delivered_at" => Time.now.utc.iso8601,
        "repository" => { "id" => repository._id, "name" => repository.name },
        "job" => {
          "id" => job._id, "trigger" => job.trigger, "status" => job.status,
          "started_at" => job.started_at, "finished_at" => job.finished_at,
          "duration_ms" => job.duration_ms,
        },
        "destinations" => job.destinations.map do |d|
          { "remote_id" => d["remote_id"], "status" => d["status"],
            "pushed" => d["pushed"], "error" => d["error"] }
        end,
        "url" => "#{Gitsalin.config.base_url}/repositories/#{ERB::Util.url_encode(repository._id)}",
      }
    end
  end
end
