# Admin-only user management for the developer API. Requires an API key whose
# owner is an admin (require_admin_key!, BaseController). Mirrors Admin::UsersController's
# guards (via UserDeletion) so the two entry points can't drift apart.
module Api
  module V1
    class UsersController < BaseController
      before_action :require_admin_key!
      before_action :set_user, only: %i[show update destroy]

      def index
        render json: User.recent.map(&:public_attributes)
      end

      def show
        render json: @user.public_attributes
      end

      def create
        user = User.new(email: params[:email], password: params[:password],
                        password_confirmation: params[:password_confirmation] || params[:password],
                        role: params[:role].presence || "user")
        if user.save
          AuditEvent.record(actor: @current_api_user, action: "user.created_via_api", target: user._id, request: request)
          render json: user.public_attributes, status: :created
        else
          render json: { error: user.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      # Only role/status are mutable here; email/password changes are out of scope for v1.
      def update
        if params.key?(:role) && @user._id == @current_api_user._id && params[:role] != "admin"
          return render json: { error: "You can't remove your own admin role." }, status: :unprocessable_entity
        end
        if params.key?(:status) && @user._id == @current_api_user._id && params[:status] != "active"
          return render json: { error: "You can't disable your own account." }, status: :unprocessable_entity
        end

        @user.role = params[:role] if params.key?(:role)
        @user.status = params[:status] if params.key?(:status)
        if @user.save
          AuditEvent.record(actor: @current_api_user, action: "user.updated_via_api", target: @user._id, request: request)
          render json: @user.public_attributes
        else
          render json: { error: @user.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      def destroy
        result = UserDeletion.call(@user, actor: @current_api_user)
        return render(json: { error: result.error }, status: :unprocessable_entity) unless result.ok?

        AuditEvent.record(actor: @current_api_user, action: "user.deleted", target: @user._id, request: request)
        head :no_content
      end

      private

      def set_user
        @user = User.find(params[:id])
        render(json: { error: "User not found" }, status: :not_found) if @user.nil?
      end
    end
  end
end
