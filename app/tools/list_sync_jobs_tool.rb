# Mirrors Api::V1::SyncJobsController#index.
class ListSyncJobsTool < ApplicationTool
  tool_name "list_sync_jobs"
  description "List a repository's recent sync runs, newest first, with status and per-destination results"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      limit: { type: [ "null", "integer" ], description: "Max results, default 25, max 100" }
    },
    required: [ "repository_id" ]
  )

  def call(repository_id:, limit: nil)
    repository = find_owned_repository(repository_id)
    jobs = SyncJob.for_repository(repository._id, limit: (limit || 25).to_i.clamp(1, 100))
    JSON.generate({ "jobs" => jobs.map(&:detailed_attributes) })
  end
end
