# Public marketing landing page (PRD/00 overview). Anonymous entry point at "/";
# signed-in visitors are sent straight to their dashboard.
class HomeController < ApplicationController
  skip_before_action :require_login
  layout "marketing"

  def index
    redirect_to dashboard_path and return if logged_in?
    @registration_open = InstanceSetting.current.open_registration?
  end
end
