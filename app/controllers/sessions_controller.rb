# Login / logout (PRD/01 FR-002, PRD/06 §5).
class SessionsController < ApplicationController
  skip_before_action :require_login, only: %i[new create]

  def new
    redirect_to dashboard_path and return if logged_in?
  end

  def create
    user = User.find_by_email(params[:email].to_s)
    if user&.active? && user.authenticate(params[:password].to_s)
      login!(user)
      AuditEvent.record(actor: user, action: "login.success", request: request)
      redirect_to dashboard_path, notice: "Signed in."
    else
      AuditEvent.record(actor: nil, action: "login.failure", request: request,
                        metadata: { "email" => params[:email].to_s })
      flash.now[:alert] = "Invalid email or password."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    logout!
    redirect_to login_path, notice: "Signed out."
  end
end
