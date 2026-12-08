# Mirrors Api::V1::RepositoriesController#sync.
class TriggerRepositorySyncTool < ApplicationTool
  tool_name "trigger_repository_sync"
  description "Manually trigger a sync run for a repository, pushing to all enabled " \
              "destinations (or a subset via target_remote_ids)"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      target_remote_ids: { type: [ "null", "array" ], description: "Destination remote ids to sync (must belong to this repository); omit to sync all enabled destinations" }
    },
    required: [ "repository_id" ]
  )
  # The sync it queues pushes to external hosts, and in exact mirror mode it deletes
  # destination refs.
  annotations(destructive_hint: true, idempotent_hint: false, open_world_hint: true)

  def call(repository_id:, target_remote_ids: nil)
    repository = find_owned_repository(repository_id)
    job = SyncRunJob.enqueue(repository, trigger: "manual", target_remote_ids: target_remote_ids)
    JSON.generate(job.public_attributes)
  rescue ArgumentError => e
    raise e.message
  end
end
