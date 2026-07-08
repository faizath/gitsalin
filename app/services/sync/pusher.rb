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
    Result = Struct.new(:remote_id, :status, :pushed, :attempts, :error, keyword_init: true)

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

      args = ["-C", @cache_path, "push"]
      args << "--force-with-lease" if @config["allow_non_fast_forward"]

      CredentialEnv.with(destination) do |ctx|
        Git::Command.run(args + [ctx[:url]] + refspecs, env: ctx[:env])
      end

      Result.new(
        remote_id: destination._id, status: "success", attempts: 1,
        pushed: { "branches" => refs[:branches].size, "tags" => refs[:tags].size }
      )
    rescue Git::CommandError => e
      Result.new(remote_id: destination._id, status: "failed", attempts: 1,
                 error: classify(e), pushed: nil)
    end

    private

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
      else
        LogRedactor.redact("push failed: #{out.lines.last&.strip}")
      end
    end
  end
end
