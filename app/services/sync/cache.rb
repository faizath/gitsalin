# Manages the per-repository bare "working mirror" clone used across syncs
# (PRD/04 §8). One bare clone per repository under the shared git-cache volume;
# created on first sync, refreshed with fetch thereafter.
module Sync
  class Cache
    def initialize(repository)
      @repository = repository
      @path = repository.cache_path
    end

    attr_reader :path

    def exists?
      Dir.exist?(File.join(@path, "objects")) || Dir.exist?(File.join(@path, "refs"))
    end

    # Ensure the bare cache exists, then fetch the latest state of the source.
    # `--prune` only affects the LOCAL cache; destinations are never pruned.
    def refresh_from_source!(source_remote)
      FileUtils.mkdir_p(File.dirname(@path))
      CredentialEnv.with(source_remote) do |ctx|
        if exists?
          Git::Command.run(
            ["-C", @path, "fetch", "--prune", ctx[:url],
             "+refs/heads/*:refs/heads/*", "+refs/tags/*:refs/tags/*"],
            env: ctx[:env]
          )
        else
          # Build the local cache. --mirror here only creates our local bare copy;
          # propagation to destinations remains additive (see Pusher).
          Git::Command.run(["clone", "--mirror", ctx[:url], @path], env: ctx[:env])
        end
      end
    end

    # Branches/tags currently in the cache, filtered by the repository's sync config.
    def selected_refs(config)
      {
        branches: filter(list("refs/heads"),
                         config.fetch("include_branches", ["*"]),
                         config.fetch("exclude_branches", [])),
        tags: filter(list("refs/tags"),
                     config.fetch("include_tags", ["*"]),
                     config.fetch("exclude_tags", [])),
      }
    end

    def head_sha
      Git::Command.run(["-C", @path, "rev-parse", "HEAD"]).strip
    rescue Git::CommandError
      nil
    end

    # Delete a corrupt cache so the next sync rebuilds it (PRD/04 §8).
    def destroy!
      FileUtils.rm_rf(@path)
    end

    private

    def list(ref_namespace)
      out = Git::Command.run(["-C", @path, "for-each-ref", "--format=%(refname:short)", ref_namespace])
      out.split("\n").map(&:strip).reject(&:empty?)
    end

    def filter(names, includes, excludes)
      self.class.filter(names, includes, excludes)
    end

    # Names matching at least one include glob and no exclude glob. Shared with the
    # pusher so exact mode prunes only refs the same filters would have selected.
    def self.filter(names, includes, excludes)
      names.select do |n|
        includes.any? { |g| File.fnmatch?(g, n, File::FNM_PATHNAME) } &&
          excludes.none? { |g| File.fnmatch?(g, n, File::FNM_PATHNAME) }
      end
    end
  end
end
