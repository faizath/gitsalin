# The user and API key a request authenticates as.
module Api
  module V1
    class MeController < BaseController
      def show
        render json: { user: @current_api_user.public_attributes, api_key: @api_key.public_attributes }
      end
    end
  end
end
