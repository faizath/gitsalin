# Orchestrates one sync run end-to-end (PRD/04 §2). Holds the per-repo lock, refreshes
# the cache from source, pushes to each destination independently (additively unless the
# repository opted into exact mirror mode), records
# results + redacted logs, updates health, and schedules retries for failed destinations.
module Sync
  class Runner
    # Retry/backoff policy (PRD/04 §4). Tunable via env.
    MAX_ATTEMPTS = ENV.fetch("GITSALIN_MAX_ATTEMPTS", 5).to_i
    RETRY_BASE = ENV.fetch("GITSALIN_RETRY_BASE_SECONDS", 30).to_i
    RETRY_MAX  = ENV.fetch("GITSALIN_RETRY_MAX_SECONDS", 3600).to_i

    # Returned when the repo is already being synced; the caller should requeue.
    LOCKED = :locked

    def self.call(sync_job_id)
      new(sync_job_id).call
    end

    def initialize(sync_job_id)
      @job = SyncJob.find!(sync_job_id)
      @repository = Repository.find!(@job.repository_id)
    end

    def call
      lock = Sync::Lock.new(@repository._id)
      return LOCKED unless lock.acquire

      watchdog = nil
      begin
        watchdog = start_watchdog(lock)
        run_locked
      ensure
        watchdog&.kill
        lock.release
      end
    end

    private

    def run_locked
      log = SyncLog.new(owner_id: @job.owner_id, sync_job_id: @job._id, repository_id: @repository._id)
      started = Time.now
      @job.status = "running"
      @job.started_at = Time.now.utc.iso8601
      @job.save

      cache = Sync::Cache.new(@repository)
      source = @repository.source_remote
      raise Git::CommandError.new("repository has no source remote") if source.nil?

      begin
        log.append(level: :info, msg: "fetching source #{source.name}")
        cache.refresh_from_source!(source)
      rescue Git::CommandError => e
        log.append(level: :error, msg: "source fetch failed: #{e.output || e.message}")
        return finalize(status: "failed", results: [], log: log, started: started)
      end

      refs = cache.selected_refs(@repository.sync_config)
      @job.source_ref_summary = { "branches" => refs[:branches].size, "tags" => refs[:tags].size,
                                  "head" => cache.head_sha }
      log.append(level: :info, msg: "source has #{refs[:branches].size} branches, #{refs[:tags].size} tags")
      if @repository.exact_mirror?
        log.append(level: :warn, msg: "exact mirror mode: destinations are force-updated and refs missing from the source are deleted")
      end

      pusher = Sync::Pusher.new(cache.path, @repository.sync_config)
      results = targets.map do |dest|
        result = pusher.push(dest, refs)
        record_destination(dest, result, log)
        result
      end

      finalize(status: derive_status(results), results: results, log: log, started: started)
    end

    # Destinations to push to: a retry targets only specified remotes, otherwise all
    # enabled destinations of the repository.
    def targets
      if @job.target_remote_ids.present?
        @job.target_remote_ids.map { |id| Remote.find(id) }.compact.select(&:enabled)
      else
        @repository.enabled_destinations
      end
    end

    def record_destination(dest, result, log)
      level = result.status == "success" ? :info : :error
      detail = if result.status != "success"
                 result.error
               elsif result.up_to_date
                 "up to date (nothing to push)"
               else
                 "ok (#{result.pushed})"
               end
      log.append(level: level, msg: "push #{dest.name}: #{detail}")
      Array(result.deleted_refs).each { |ref| log.append(level: :warn, msg: "deleted #{ref} on #{dest.name}") }
      dest.last_status = result.status == "success" ? "success" : "failed"
      dest.last_synced_at = Time.now.utc.iso8601
      dest.last_error = result.status == "success" ? nil : result.error
      dest.save
    end

    def derive_status(results)
      return "failed" if results.any? && results.all? { |r| r.status == "failed" }
      return "partial" if results.any? { |r| r.status == "failed" }
      "success"
    end

    def finalize(status:, results:, log:, started:)
      log.save
      @job.log_id = log._id
      @job.destinations = results.map do |r|
        { "remote_id" => r.remote_id, "status" => r.status, "pushed" => r.pushed,
          "attempts" => attempt_for(r.remote_id), "error" => r.error }
      end
      @job.status = status
      @job.finished_at = Time.now.utc.iso8601
      @job.duration_ms = ((Time.now - started) * 1000).to_i
      @job.save

      update_repository_health(status)
      schedule_retries(results)
      Sync::Notifier.dispatch(@job, @repository)
      status
    end

    # This run's attempt number for a destination (1 + attempts already made).
    def attempt_for(remote_id)
      base = 1
      if @job.retry_of
        parent = SyncJob.find(@job.retry_of)
        prev = parent&.destinations&.find { |d| d["remote_id"] == remote_id }
        base = (prev&.dig("attempts") || 1) + 1
      end
      base
    end

    def update_repository_health(status)
      @repository.health = case status
                           when "success" then "healthy"
                           when "partial" then "degraded"
                           else "failing"
                           end
      @repository.last_synced_at = Time.now.utc.iso8601
      @repository.save
    end

    # Enqueue a retry for destinations that failed with a retryable error, until
    # MAX_ATTEMPTS is reached (PRD/04 §4).
    def schedule_retries(results)
      failed = results.select { |r| r.status == "failed" && retryable?(r) }
      return if failed.empty?

      to_retry = failed.select { |r| attempt_for(r.remote_id) < MAX_ATTEMPTS }
      return if to_retry.empty?

      attempts = to_retry.map { |r| attempt_for(r.remote_id) }.min
      delay = [RETRY_BASE * (2**(attempts - 1)), RETRY_MAX].min + rand(0..RETRY_BASE)

      retry_job = SyncJob.new(
        owner_id: @job.owner_id, repository_id: @repository._id,
        trigger: "retry", retry_of: @job._id,
        target_remote_ids: to_retry.map(&:remote_id)
      )
      retry_job.save
      SyncRunJob.set(queue: "sync").perform_in(delay, retry_job._id)
    end

    def retryable?(result)
      # auth/host-key/diverged/refused are permanent; unreachable/other are transient (PRD/04 §7)
      msg = result.error.to_s
      !(msg.include?("authentication failed") ||
        msg.include?("host key") ||
        msg.include?("rejected") ||
        msg.include?("refusing"))
    end

    def start_watchdog(lock)
      Thread.new do
        loop do
          sleep(60)
          lock.renew
        end
      end
    end
  end
end
