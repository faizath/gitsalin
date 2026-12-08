# Every mirror (enabled destination) of the API key owner whose last sync never ran or
# failed, across all repositories. Shares Remote.unsynced_for_owner_page and its
# presenter with the list_unsynced_destinations MCP tool.
module Api
  module V1
    class UnsyncedDestinationsController < BaseController
      def index
        statuses, error = Remote.unsynced_statuses_from(params[:status])
        return render(json: { error: error }, status: :unprocessable_entity) if error

        page = Remote.unsynced_for_owner_page(@current_api_user._id, statuses: statuses,
                                              limit: params[:limit] || 25, skip: params[:skip] || 0)
        render json: Remote.present_unsynced_page(page)
      end
    end
  end
end
