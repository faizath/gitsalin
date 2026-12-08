# Mirrors Api::V1::UnsyncedDestinationsController#index.
class ListUnsyncedDestinationsTool < ApplicationTool
  tool_name "list_unsynced_destinations"
  description "List the caller's mirrors (enabled destinations, across all repositories) whose last " \
              "sync never ran or failed, with their repository. Reflects the last sync attempt, not live drift."

  input_schema(
    properties: {
      status: { type: [ "null", "string" ], description: "Comma-separated subset of never,failed (default both)" },
      limit: { type: [ "null", "integer" ], description: "Max results, default 25, max 100" },
      skip: { type: [ "null", "integer" ], description: "Number of results to skip, default 0" }
    }
  )

  def call(status: nil, limit: nil, skip: nil)
    statuses, error = Remote.unsynced_statuses_from(status)
    raise error if error

    page = Remote.unsynced_for_owner_page(current_api_user._id, statuses: statuses, limit: limit || 25, skip: skip || 0)
    JSON.generate(Remote.present_unsynced_page(page))
  end
end
