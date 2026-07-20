# Account registration (PRD/01 FR-001). First registered user becomes admin;
# subsequent registrations follow the instance registration policy (PRD/01 FR-071).
class RegistrationsController < ApplicationController
  skip_before_action :require_login, only: %i[new create]

  def new
    redirect_to dashboard_path and return if logged_in?
    @user = User.new
  end

  def create
    redirect_to dashboard_path and return if logged_in?

    first_user = User.none?
    unless first_user || registration_open?
      redirect_to login_path, alert: "Registration is closed on this instance." and return
    end

    @user = User.new(
      email: params.dig(:user, :email),
      password: params.dig(:user, :password),
      password_confirmation: params.dig(:user, :password_confirmation),
      role: first_user ? "admin" : "user",
    )

    if @user.save
      login!(@user)
      AuditEvent.record(actor: @user, action: "user.registered", request: request)
      notice = first_user ? "Welcome — your admin account is ready." : "Account created."
      redirect_to dashboard_path, notice: notice
    else
      flash.now[:alert] = @user.errors.full_messages.to_sentence
      render :new, status: :unprocessable_entity
    end
  end

  private

  def registration_open?
    InstanceSetting.current.open_registration?
  end
end
