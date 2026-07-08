# Pushes selected branches and tags from the cache to a single destination,
# ADDITIVELY (PRD/04 §3, invariant PRD/04 §10). This is the safety-critical path:
#
#  - only explicit `refs/heads/<b>:refs/heads/<b>` and `refs/tags/<t>:refs/tags/<t>`
#    refspecs are ever generated — never a leading-colon (delete) refspec.
#  - never uses --mirror, --prune, or --delete.
#  - --force-with-lease is used ONLY when the repo opts into non-fast-forward updates,
#    and even then it can only overwrite, never delete a ref.
module Sync
  class Pusher
    Result = Struct.new(:remote_id, :status, :pushed, :attempts, :error, :up_to_date, keyword_init: true)

    def initialize(cache_path, config)
      @cache_path = cache_path
      @config = config
    end

    def push(destination, refs)
      refspecs = build_refspecs(refs)
      if refspecs.empty?
        return Result.new(remote_id: destination._id, status: "success",
                          pushed: { "branches" => 0, "tags" => 0 }, attempts: 1)
      end

      # Nothing to do when the destination already holds every selected ref at the
      # same commit as the cache — skip the push, record success, never retry.
      if up_to_date?(destination, refs)
        return Result.new(remote_id: destination._id, status: "success", attempts: 1,
                          up_to_date: true, pushed: { "branches" => 0, "tags" => 0 })
      end

      args = ["-C", @cache_path, "push"]
      args << "--force-with-lease" if @config["allow_non_fast_forward"]

      out = CredentialEnv.with(destination) do |ctx|
        Git::Command.run(args + [ctx[:url]] + refspecs, env: ctx[:env])
      end

      Result.new(
        remote_id: destination._id, status: "success", attempts: 1,
        up_to_date: out.to_s.match?(/Everything up-to-date/i),
        pushed: { "branches" => refs[:branches].size, "tags" => refs[:tags].size }
      )
    rescue Git::CommandError => e
      # Defensive: a push that git still reports as up-to-date is a success, not a failure.
      if e.output.to_s.match?(/up.?to.?date/i)
        return Result.new(remote_id: destination._id, status: "success", attempts: 1,
                          up_to_date: true, pushed: { "branches" => 0, "tags" => 0 })
      end
      Result.new(remote_id: destination._id, status: "failed", attempts: 1,
                 error: classify(e), pushed: nil)
    end

    private

    # True when every selected ref already exists on the destination at the same SHA
    # as the cache, so a push would be a no-op. Resolving the destination uses the same
    # `git ls-remote` pattern as RemoteTester. On any failure we return false so an
    # actual push still runs (and surfaces a real error if the remote is unreachable).
    def up_to_date?(destination, refs)
      remote = remote_refs(destination)
      return false if remote.empty?

      selected = refs[:branches].map { |b| "refs/heads/#{b}" } +
                 refs[:tags].map { |t| "refs/tags/#{t}" }
      return false if selected.empty?

      selected.all? do |ref|
        local = cache_sha(ref)
        local && remote[ref] == local
      end
    rescue Git::CommandError
      false
    end

    # refname => SHA for every ref advertised by the destination. Peeled annotated-tag
    # entries (`refs/tags/x^{}`) are dropped so tag object SHAs compare consistently.
    def remote_refs(destination)
      out = CredentialEnv.with(destination) do |ctx|
        Git::Command.run(["-C", @cache_path, "ls-remote", ctx[:url]], env: ctx[:env], timeout: 60)
      end
      out.lines.each_with_object({}) do |line, acc|
        sha, ref = line.strip.split(/\s+/, 2)
        next if sha.nil? || ref.nil? || ref.end_with?("^{}")
        acc[ref] = sha
      end
    end

    def cache_sha(ref)
      Git::Command.run(["-C", @cache_path, "rev-parse", "--verify", ref]).strip
    rescue Git::CommandError
      nil
    end

    def build_refspecs(refs)
      specs = []
      # Guard the invariant: assert no refspec can ever delete.
      refs[:branches].each { |b| specs << "refs/heads/#{b}:refs/heads/#{b}" }
      refs[:tags].each { |t| specs << "refs/tags/#{t}:refs/tags/#{t}" }
      specs.each { |s| raise "unsafe delete refspec generated" if s.start_with?(":") }
      specs
    end

    # Human-readable, redacted, actionable message (PRD/04 §7 error taxonomy).
    def classify(error)
      out = error.output.to_s
      case out
      when /Authentication failed|could not read Username|Permission denied|403/i
        "authentication failed"
      when /Could not resolve host|unable to access|Connection refused|timed out/i
        "destination unreachable"
      when /non-fast-forward|rejected/i
        "rejected: destination has diverged (enable force to overwrite)"
      when /Host key verification failed/i
        "SSH host key verification failed"
      when /Repository not found|repository does not exist|not have access|Could not read from remote repository/i
        "destination repository not found — check the URL and credential"
      else
        LogRedactor.redact("push failed: #{out.lines.last&.strip}")
      end
    end
  end
end
