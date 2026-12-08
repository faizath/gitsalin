# Pushes selected branches and tags from the cache to a single destination. This is
# the safety-critical path. In the default ADDITIVE mode (PRD/04 §3, invariant
# PRD/04 §10):
#
#  - only explicit `refs/heads/<b>:refs/heads/<b>` and `refs/tags/<t>:refs/tags/<t>`
#    refspecs are ever generated — never a leading-colon (delete) refspec.
#  - never uses --mirror, --prune, or --delete.
#  - --force-with-lease is used ONLY when the repo opts into non-fast-forward updates,
#    and even then it can only overwrite, never delete a ref.
#
# In EXACT mode (an explicit per-repository opt-in) every selected ref is force-pushed
# and destination branches/tags that the filters select but the source no longer has
# are deleted. Deletion is still bounded: only refs/heads and refs/tags matching the
# repository's include/exclude globs, and never when the source has no branches.
module Sync
  class Pusher
    Result = Struct.new(:remote_id, :status, :pushed, :attempts, :error, :up_to_date,
                        :deleted_refs, keyword_init: true)

    # Flags in `git push --porcelain` output (git-push(1), OUTPUT).
    FORCED_FLAG = "+"
    DELETED_FLAG = "-"

    def initialize(cache_path, config)
      @cache_path = cache_path
      @config = config
    end

    def push(destination, refs)
      return push_exact(destination, refs) if exact?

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

    def exact?
      @config["sync_mode"] == "exact"
    end

    # Make the destination's selected branches and tags identical to the source.
    def push_exact(destination, refs)
      # An empty source almost always means a broken fetch or a wrong URL; mirroring
      # it would delete every branch on every destination.
      if refs[:branches].empty?
        return Result.new(remote_id: destination._id, status: "failed", attempts: 1, pushed: nil,
                          error: "refusing exact mirror: source has no branches")
      end

      remote = remote_refs(destination)
      stale = stale_refs(remote, refs)
      if stale.empty? && matches?(remote, refs)
        return Result.new(remote_id: destination._id, status: "success", attempts: 1, up_to_date: true,
                          pushed: { "branches" => 0, "tags" => 0, "forced" => 0, "deleted" => 0 },
                          deleted_refs: [])
      end

      refspecs = selected_ref_names(refs).map { |r| "+#{r}:#{r}" } + stale.map { |r| ":#{r}" }
      out = CredentialEnv.with(destination) do |ctx|
        Git::Command.run([ "-C", @cache_path, "push", "--porcelain", ctx[:url] ] + refspecs, env: ctx[:env])
      end

      flags = porcelain_flags(out)
      deleted = flags.select { |_, flag| flag == DELETED_FLAG }.keys.sort
      Result.new(
        remote_id: destination._id, status: "success", attempts: 1, up_to_date: false,
        pushed: { "branches" => refs[:branches].size, "tags" => refs[:tags].size,
                  "forced" => flags.count { |_, flag| flag == FORCED_FLAG }, "deleted" => deleted.size },
        deleted_refs: deleted
      )
    rescue Git::CommandError => e
      Result.new(remote_id: destination._id, status: "failed", attempts: 1,
                 error: classify(e), pushed: nil)
    end

    # Destination branches/tags the repository's filters select but the source no
    # longer has. Anything outside refs/heads and refs/tags is left alone.
    def stale_refs(remote, refs)
      selected = selected_ref_names(refs)
      branches = filtered_remote_names(remote, "refs/heads/", "include_branches", "exclude_branches")
      tags = filtered_remote_names(remote, "refs/tags/", "include_tags", "exclude_tags")
      (branches + tags - selected).sort
    end

    def filtered_remote_names(remote, prefix, include_key, exclude_key)
      names = remote.keys.select { |ref| ref.start_with?(prefix) }.map { |ref| ref.delete_prefix(prefix) }
      Sync::Cache.filter(names, @config.fetch(include_key, [ "*" ]), @config.fetch(exclude_key, []))
                 .map { |name| "#{prefix}#{name}" }
    end

    # refname => porcelain flag for each ref line in `git push --porcelain` output.
    def porcelain_flags(out)
      out.to_s.lines.each_with_object({}) do |line, acc|
        flag, spec, = line.chomp.split("\t", 3)
        next if spec.nil? || flag.to_s.length != 1
        acc[spec.split(":", 2).last] = flag
      end
    end

    def selected_ref_names(refs)
      refs[:branches].map { |b| "refs/heads/#{b}" } + refs[:tags].map { |t| "refs/tags/#{t}" }
    end

    # True when every selected ref already exists on the destination at the same SHA
    # as the cache, so a push would be a no-op. Resolving the destination uses the same
    # `git ls-remote` pattern as RemoteTester. On any failure we return false so an
    # actual push still runs (and surfaces a real error if the remote is unreachable).
    def up_to_date?(destination, refs)
      matches?(remote_refs(destination), refs)
    rescue Git::CommandError
      false
    end

    def matches?(remote, refs)
      return false if remote.empty?

      selected = selected_ref_names(refs)
      return false if selected.empty?

      selected.all? do |ref|
        local = cache_sha(ref)
        local && remote[ref] == local
      end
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
      when /refusing to delete the current branch|deletion of the current branch prohibited/i
        "rejected: destination refuses to delete its default branch (change it on the destination)"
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
