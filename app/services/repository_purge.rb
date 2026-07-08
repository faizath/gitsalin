# Tears down a repository and everything attached to it: destinations, source
# remote, sync jobs, and the on-disk cache clone (PRD/01 FR-011). Shared by the
# owner-facing repository delete and admin user deletion so the teardown never
# drifts between the two paths (no orphan remotes/jobs/cache).
module RepositoryPurge
  module_function

  def call(repository)
    repository.destinations.each(&:destroy)
    repository.source_remote&.destroy
    SyncJob.for_repository(repository._id, limit: 1000).each(&:destroy)
    Sync::Cache.new(repository).destroy!
    repository.destroy
  end
end
