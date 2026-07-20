# Sync job detail with redacted per-destination results and log (PRD/01 FR-050/051).
class SyncJobsController < ApplicationController
  def show
    @repository = Repository.find(params[:repository_id])
    if @repository.nil? || @repository.owner_id != current_user._id
      redirect_to dashboard_path, alert: "Not found." and return
    end
    @job = SyncJob.find(params[:id])
    if @job.nil? || @job.repository_id != @repository._id
      redirect_to repository_path(@repository._id), alert: "Job not found." and return
    end
    @log = (SyncLog.find(@job.log_id) if @job.log_id)
    @remotes = Remote.for_repository(@repository._id).index_by(&:_id)
  end
end
