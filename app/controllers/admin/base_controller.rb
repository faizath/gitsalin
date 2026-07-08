# Base for all admin-only controllers. require_login runs first (ApplicationController),
# then require_admin gates the whole area (PRD/01 FR-004).
module Admin
  class BaseController < ApplicationController
    before_action :require_admin
  end
end
