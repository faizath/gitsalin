# Admin user management: list all users and delete one, cascading their owned data
# (PRD/01 FR-004). Disabling a user is already handled by status=disabled elsewhere.
module Admin
  class UsersController < BaseController
    before_action :set_user, only: %i[destroy]

    def index
      @users = User.recent
      @registration_open = InstanceSetting.current.open_registration?
    end

    # Delete a user and everything they own. Guards: never delete yourself, never
    # delete the last remaining admin. Owned repositories are torn down via the same
    # RepositoryPurge used by the owner-facing delete, plus the user's credentials.
    def destroy
      result = UserDeletion.call(@user, actor: current_user)
      return redirect_to(admin_users_path, alert: result.error) unless result.ok?

      AuditEvent.record(actor: current_user, action: "user.deleted", target: @user._id, request: request)
      redirect_to admin_users_path, notice: "User deleted."
    end

    private

    def set_user
      @user = User.find(params[:id])
      redirect_to admin_users_path, alert: "User not found." if @user.nil?
    end
  end
end
