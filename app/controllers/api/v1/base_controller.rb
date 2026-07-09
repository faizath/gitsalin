# Base for the developer JSON API (/api/v1). Machine-to-machine: bearer-token
# authenticated via ApiKey, no session/cookies/CSRF — same reasoning as
# WebhooksController for why this doesn't inherit ApplicationController.
module Api
  module V1
    class BaseController < ActionController::Base
      skip_forgery_protection

      before_action :authenticate_api_key!

      rescue_from ActiveModel::ValidationError do |e|
        render json: { error: e.model.errors.full_messages.to_sentence }, status: :unprocessable_entity
      end

      private

      def authenticate_api_key!
        token = request.headers["Authorization"]&.delete_prefix("Bearer ")
        @api_key = ApiKey.authenticate(token)
        return render(json: { error: "Invalid or missing API key" }, status: :unauthorized) unless @api_key

        @current_api_user = User.find(@api_key.owner_id)
        render(json: { error: "Account disabled" }, status: :unauthorized) unless @current_api_user&.active?
      end

      def require_admin_key!
        return if @current_api_user.admin?
        render json: { error: "Admin API key required" }, status: :forbidden
      end
    end
  end
end
