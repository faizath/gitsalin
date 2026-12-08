require "test_helper"
require "open3"

# Exercises Sync::Pusher against real on-disk git repositories: a bare "cache" that
# stands in for the mirrored source and a bare destination with drifted refs.
class Sync::PusherTest < ActiveSupport::TestCase
  Destination = Struct.new(:_id, :url, :credential)

  setup do
    @dir = Dir.mktmpdir("gitsalin-pusher-test")
    @work = File.join(@dir, "work")
    @cache = File.join(@dir, "cache.git")
    @dest_path = File.join(@dir, "dest.git")

    git("init", "-q", "-b", "main", @work)
    commit("first")
    git("-C", @work, "branch", "feature")
    git("-C", @work, "tag", "-a", "v1", "-m", "v1")

    # The destination starts as a copy of the source, then drifts.
    git("clone", "-q", "--mirror", @work, @dest_path)
    drift = File.join(@dir, "drift")
    git("clone", "-q", @dest_path, drift)
    git("-C", drift, "commit", "-q", "--allow-empty", "-m", "diverged")
    git("-C", drift, "push", "-q", "--force", "origin", "HEAD:refs/heads/main")
    git("-C", drift, "push", "-q", "origin", "HEAD:refs/heads/gone", "HEAD:refs/heads/wip/keep",
        "HEAD:refs/pull/1/head")
    git("-C", drift, "tag", "old-tag")
    git("-C", drift, "push", "-q", "origin", "refs/tags/old-tag")

    # The source moves on and the cache mirrors it, as Sync::Cache would.
    commit("second")
    git("clone", "-q", "--mirror", @work, @cache)

    @destination = Destination.new("remote:dest", @dest_path, nil)
  end

  teardown do
    FileUtils.rm_rf(@dir)
  end

  test "exact mode makes filtered branches and tags match the source" do
    result = pusher(exact_config).push(@destination, cache_refs)

    assert_equal "success", result.status, result.error
    assert_equal ref_shas(@cache, "refs/heads/main"), ref_shas(@dest_path, "refs/heads/main")
    assert_equal %w[refs/heads/gone refs/tags/old-tag], result.deleted_refs
    assert_equal 2, result.pushed["deleted"]
    assert_equal 1, result.pushed["forced"]
    assert_equal %w[refs/heads/feature refs/heads/main refs/heads/wip/keep refs/pull/1/head refs/tags/v1],
                 dest_refs
  end

  test "exact mode reports up to date once the destination matches" do
    pusher(exact_config).push(@destination, cache_refs)
    result = pusher(exact_config).push(@destination, cache_refs)

    assert_equal "success", result.status
    assert result.up_to_date
    assert_empty result.deleted_refs
  end

  test "exact mode refuses to push when the source has no branches" do
    before = dest_refs
    result = pusher(exact_config).push(@destination, { branches: [], tags: [] })

    assert_equal "failed", result.status
    assert_match(/refusing exact mirror/, result.error)
    assert_equal before, dest_refs
  end

  test "additive mode never deletes and does not overwrite diverged branches" do
    result = pusher(Repository.new.default_sync_config).push(@destination, cache_refs)

    assert_equal "failed", result.status
    assert_match(/rejected/, result.error)
    assert_includes dest_refs, "refs/heads/gone"
    assert_includes dest_refs, "refs/tags/old-tag"
  end

  private

  def exact_config
    Repository.new.default_sync_config.merge("sync_mode" => "exact", "exclude_branches" => [ "wip/*" ])
  end

  def pusher(config)
    Sync::Pusher.new(@cache, config)
  end

  def cache_refs
    Sync::Cache.new(Struct.new(:cache_path).new(@cache)).selected_refs(exact_config)
  end

  def dest_refs
    git("-C", @dest_path, "for-each-ref", "--format=%(refname)").split("\n").sort
  end

  def ref_shas(repo, ref)
    git("-C", repo, "rev-parse", ref).strip
  end

  def commit(message)
    git("-C", @work, "commit", "-q", "--allow-empty", "-m", message)
  end

  def git(*args)
    env = { "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.invalid",
            "GIT_COMMITTER_NAME" => "Test", "GIT_COMMITTER_EMAIL" => "test@example.invalid",
            "GIT_CONFIG_NOSYSTEM" => "1", "GIT_CONFIG_GLOBAL" => File::NULL }
    out, status = Open3.capture2e(env, "git", *args)
    raise "git #{args.join(' ')} failed: #{out}" unless status.success?
    out
  end
end
