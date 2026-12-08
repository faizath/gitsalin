module Api
  module V1
    # Composite create: Repository + required source Remote + required first
    # destination Remote in one call, returning the webhook URL/secret needed
    # to configure the source host's webhook. Delegates the multi-document
    # create-with-rollback logic to RepositorySyncCreator (CouchModel has no
    # transactions — see app/models/couch_model.rb).
    class RepositorySyncsController < BaseController
      def create
        result = RepositorySyncCreator.call(
          owner: @current_api_user,
          name: params[:name],
          description: params[:description],
          webhook_signature_required: signature_required_param,
          source_url: params[:source_url],
          source_credential_id: params[:source_credential_id],
          destination_url: params[:destination_url],
          destination_name: params[:destination_name],
          destination_credential_id: params[:destination_credential_id],
          sync_mode: params[:sync_mode],
          confirm_name: params[:confirm_name],
        )
        if result.ok?
          render json: RepositorySyncCreator.present(result), status: :created
        else
          render json: { error: result.error }, status: :unprocessable_entity
        end
      end

      private

      def signature_required_param
        return nil unless params.key?(:webhook_signature_required)
        ActiveModel::Type::Boolean.new.cast(params[:webhook_signature_required])
      end
    end
  end
end
