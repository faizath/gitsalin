# Read-only access to a repository's sync destinations (Remote records with
# role == "destination") for the developer API. Scoped to the API key owner via
# the parent repository, mirroring Api::V1::RepositoriesController#set_repository.
# Create/update/destroy remain web-UI-only for now (RemotesController).
module Api
  module V1
    class DestinationsController < BaseController
      before_action :set_repository
      before_action :set_destination, only: %i[show]

      def index
        render json: @repository.destinations.map(&:public_attributes)
      end

      def show
        render json: @destination.public_attributes
      end

      private

      def set_repository
        @repository = Repository.find(params[:repository_id])
        if @repository.nil? || @repository.owner_id != @current_api_user._id
          render json: { error: "Repository not found" }, status: :not_found
        end
      end

      def set_destination
        return if performed? # set_repository already rendered 404

        @destination = Remote.find(params[:id])
        if @destination.nil? || @destination.repository_id != @repository._id || !@destination.destination?
          render json: { error: "Destination not found" }, status: :not_found
        end
      end
    end
  end
end
