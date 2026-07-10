# Access to a repository's sync destinations (Remote records with
# role == "destination") for the developer API. Scoped to the API key owner via
# the parent repository, mirroring Api::V1::RepositoriesController#set_repository.
# Update remains web-UI-only for now (RemotesController).
module Api
  module V1
    class DestinationsController < BaseController
      before_action :set_repository
      before_action :set_destination, only: %i[show destroy]

      def index
        render json: @repository.destinations.map(&:public_attributes)
      end

      def show
        render json: @destination.public_attributes
      end

      def create
        credential_id = params[:credential_id].presence
        if credential_id && !owned_credential?(credential_id)
          return render json: { error: "Credential not found" }, status: :unprocessable_entity
        end

        destination = Remote.new(
          owner_id: @current_api_user._id, repository_id: @repository._id, role: "destination",
          name: params[:name].presence || "destination", url: params[:url], credential_id: credential_id,
        )
        if destination.save
          @repository.destination_remote_ids = (@repository.destination_remote_ids + [destination._id]).uniq
          @repository.save
          render json: destination.public_attributes, status: :created
        else
          render json: { error: destination.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      def destroy
        @destination.destroy
        @repository.destination_remote_ids -= [@destination._id]
        @repository.save
        head :no_content
      end

      private

      def owned_credential?(id)
        credential = Credential.find(id)
        credential && credential.owner_id == @current_api_user._id
      end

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
