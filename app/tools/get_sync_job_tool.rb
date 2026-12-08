# Mirrors Api::V1::SyncJobsController#show.
class GetSyncJobTool < ApplicationTool
  tool_name "get_sync_job"
  description "Get one sync run: status, timing, and per-destination results. `finished` is true once " \
              "the run ended (success, partial, failed, or canceled); poll until then to follow a sync."

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      id: { type: "string", minLength: 1, description: "Sync job id (returned by trigger_repository_sync)" }
    },
    required: [ "repository_id", "id" ]
  )

  def call(repository_id:, id:)
    JSON.generate(find_owned_job(repository_id, id).detailed_attributes)
  end
end
