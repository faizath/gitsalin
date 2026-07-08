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
      if @user._id == current_user._id
        redirect_to admin_users_path, alert: "You can't delete your own account." and return
      end
      if @user.admin? && User.admins.count <= 1
        redirect_to admin_users_path, alert: "Can't delete the last admin." and return
      end

      Repository.for_owner(@user._id).each { |repo| RepositoryPurge.call(repo) }
      Credential.for_owner(@user._id).each(&:destroy)
      @user.destroy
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
