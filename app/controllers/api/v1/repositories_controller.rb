# CRUD on the Repository resource itself for the developer API, scoped to the
# API key owner (mirrors RepositoriesController#set_repository's owner scoping).
# Remotes/destinations are out of scope for v1.
module Api
  module V1
    class RepositoriesController < BaseController
      before_action :set_repository, only: %i[show update destroy sync]

      def index
        page = Repository.for_owner_page(@current_api_user._id, q: params[:q], limit: params[:limit] || 25, skip: params[:skip] || 0)
        render json: {
          repositories: page[:repositories].map(&:public_attributes),
          has_more: page[:has_more], limit: page[:limit], skip: page[:skip],
        }
      end

      def show
        render json: @repository.public_attributes
      end

      def create
        repository = Repository.new(
          owner_id: @current_api_user._id,
          name: params[:name],
          description: params[:description],
          webhook_signature_required: signature_required_param,
        )
        if params.key?(:sync_mode) &&
           (error = repository.change_sync_mode(params[:sync_mode], confirm_name: params[:confirm_name]))
          return render json: { error: error }, status: :unprocessable_entity
        end
        if repository.save
          repository.audit_sync_mode_change("additive", actor: @current_api_user, request: request)
          render json: repository.public_attributes, status: :created
        else
          render json: { error: repository.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      def update
        @repository.name = params[:name] if params.key?(:name)
        @repository.description = params[:description] if params.key?(:description)
        @repository.webhook_signature_required = signature_required_param if params.key?(:webhook_signature_required)
        previous_mode = @repository.sync_mode
        if params.key?(:sync_mode) &&
           (error = @repository.change_sync_mode(params[:sync_mode], confirm_name: params[:confirm_name]))
          return render json: { error: error }, status: :unprocessable_entity
        end
        if @repository.save
          @repository.audit_sync_mode_change(previous_mode, actor: @current_api_user, request: request)
          render json: @repository.public_attributes
        else
          render json: { error: @repository.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      def destroy
        RepositoryPurge.call(@repository)
        head :no_content
      end

      def sync
        job = SyncRunJob.enqueue(@repository, trigger: "manual", target_remote_ids: params[:target_remote_ids])
        render json: job.public_attributes, status: :created
      rescue ArgumentError => e
        render json: { error: e.message }, status: :unprocessable_entity
      end

      private

      def signature_required_param
        return nil unless params.key?(:webhook_signature_required)
        ActiveModel::Type::Boolean.new.cast(params[:webhook_signature_required])
      end

      def set_repository
        @repository = Repository.find(params[:id])
        if @repository.nil? || @repository.owner_id != @current_api_user._id
          render json: { error: "Repository not found" }, status: :not_found
        end
      end
    end
  end
end
