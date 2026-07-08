# Authenticated landing page (PRD/01 FR-012, PRD/08 §3). Lists the current user's
# repositories with health at a glance. Full repository management lands in a later task.
class DashboardController < ApplicationController
  def index
    @repositories = Repository.for_owner(current_user._id)
  end
end
