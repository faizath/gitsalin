# Self-service account page — lets a signed-in user change their own password.
class ProfilesController < ApplicationController
  def show
    @user = current_user
  end

  def update
    @user = current_user

    unless @user.authenticate(params.dig(:user, :current_password).to_s)
      flash.now[:alert] = "Current password is incorrect."
      render :show, status: :unprocessable_entity and return
    end

    @user.password = params.dig(:user, :password)
    @user.password_confirmation = params.dig(:user, :password_confirmation)

    if @user.save
      redirect_to profile_path, notice: "Password updated."
    else
      flash.now[:alert] = @user.errors.full_messages.to_sentence
      render :show, status: :unprocessable_entity
    end
  end
end
