# Authenticated landing page (PRD/01 FR-012, PRD/08 §3). Lists the current user's
# repositories with health at a glance. Full repository management lands in a later task.
class DashboardController < ApplicationController
  def index
    @q = params[:q].presence
    page = Repository.for_owner_page(current_user._id, q: @q, limit: 20, skip: params[:skip].to_i)
    @repositories = page[:repositories]
    @has_more = page[:has_more]
    @skip = page[:skip]
    @limit = page[:limit]
    @unsynced = Remote.unsynced_for_owner_page(current_user._id, limit: 100)
  end

  # Mirrors whose last sync never ran or failed, across all of the user's repositories.
  def unsynced
    page = Remote.unsynced_for_owner_page(current_user._id, limit: 25, skip: params[:skip].to_i)
    @destinations = page[:destinations]
    @has_more = page[:has_more]
    @skip = page[:skip]
    @limit = page[:limit]
    ids = @destinations.map(&:repository_id).uniq
    @repositories = ids.empty? ? {} : Repository.where({ "_id" => { "$in" => ids } }).index_by(&:_id)
  end
end
