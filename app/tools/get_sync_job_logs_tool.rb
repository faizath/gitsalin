# Mirrors Api::V1::SyncJobsController#logs.
class GetSyncJobLogsTool < ApplicationTool
  tool_name "get_sync_job_logs"
  description "Get the redacted log lines of one sync run"

  input_schema(
    properties: {
      repository_id: { type: "string", minLength: 1, description: "Repository id" },
      id: { type: "string", minLength: 1, description: "Sync job id" }
    },
    required: [ "repository_id", "id" ]
  )

  def call(repository_id:, id:)
    job = find_owned_job(repository_id, id)
    JSON.generate({ "job_id" => job._id, "lines" => job.log_lines })
  end
end
