# Sidekiq entrypoint for a sync run (PRD/04). Thin wrapper: delegate to Sync::Runner,
# and if the repository is already locked by another run, requeue with jitter so a
# single later run coalesces intervening changes (PRD/04 §5).
class SyncRunJob
  include Sidekiq::Job

  sidekiq_options queue: "sync", retry: 3

  REQUEUE_DELAY = 15 # seconds + jitter

  def perform(sync_job_id)
    result = Sync::Runner.call(sync_job_id)
    if result == Sync::Runner::LOCKED
      self.class.perform_in(REQUEUE_DELAY + rand(0..REQUEUE_DELAY), sync_job_id)
    end
  end

  # Create a queued SyncJob doc and enqueue it (used by webhook/manual/scheduled
  # triggers). Returns the SyncJob.
  def self.enqueue(repository, trigger:, target_remote_ids: nil)
    if target_remote_ids.present?
      invalid = target_remote_ids - repository.destination_remote_ids
      raise ArgumentError, "target_remote_ids not part of this repository: #{invalid.join(', ')}" if invalid.any?
    end

    job = SyncJob.new(
      owner_id: repository.owner_id,
      repository_id: repository._id,
      trigger: trigger,
      target_remote_ids: target_remote_ids,
    )
    job.save!
    perform_async(job._id)
    job
  end
end
