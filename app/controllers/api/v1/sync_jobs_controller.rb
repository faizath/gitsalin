# Sync runs of one repository, so API callers can follow a sync they triggered.
# Scoped to the API key owner via the parent repository.
module Api
  module V1
    class SyncJobsController < BaseController
      before_action :set_repository
      before_action :set_job, only: %i[show logs]

      def index
        limit = (params[:limit] || 25).to_i.clamp(1, 100)
        render json: { jobs: SyncJob.for_repository(@repository._id, limit: limit).map(&:detailed_attributes) }
      end

      def show
        render json: @job.detailed_attributes
      end

      def logs
        render json: { job_id: @job._id, lines: @job.log_lines }
      end

      private

      def set_repository
        @repository = Repository.find(params[:repository_id])
        return if @repository && @repository.owner_id == @current_api_user._id

        render json: { error: "Repository not found" }, status: :not_found
      end

      def set_job
        @job = SyncJob.find_for_repository(@repository, params[:id])
        render json: { error: "Job not found" }, status: :not_found unless @job
      end
    end
  end
end
