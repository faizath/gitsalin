# CRUD on the Credential vault for the developer API, scoped to the API key
# owner (mirrors CredentialsController's secret-handling semantics: auth_type is
# immutable, a blank/omitted secret on update leaves the existing one untouched).
module Api
  module V1
    class CredentialsController < BaseController
      before_action :set_credential, only: %i[show update destroy]

      def index
        render json: Credential.for_owner(@current_api_user._id).map(&:public_attributes)
      end

      def show
        render json: @credential.public_attributes
      end

      def create
        credential = Credential.new(
          owner_id: @current_api_user._id,
          name: params[:name],
          auth_type: params[:auth_type],
          username: params[:username],
        )
        apply_secret(credential, params)
        if credential.errors.empty? && credential.secret.present? && credential.save
          render json: credential.public_attributes, status: :created
        else
          messages = credential.errors.full_messages
          messages += ["Secret is required"] if credential.secret.blank?
          render json: { error: messages.uniq.to_sentence }, status: :unprocessable_entity
        end
      end

      def update
        @credential.name = params[:name] if params.key?(:name)
        @credential.username = params[:username] if params.key?(:username)
        apply_secret(@credential, params) if params.key?(:token) || params.key?(:private_key)

        if @credential.errors.empty? && @credential.save
          render json: @credential.public_attributes
        else
          render json: { error: @credential.errors.full_messages.to_sentence }, status: :unprocessable_entity
        end
      end

      def destroy
        if Remote.for_owner(@current_api_user._id, { "credential_id" => @credential._id }).any?
          return render json: { error: "Credential is still used by a remote." }, status: :unprocessable_entity
        end
        @credential.destroy
        head :no_content
      end

      private

      def apply_secret(credential, params)
        if credential.ssh?
          key = params[:private_key]
          return if key.blank?
          credential.secret = key
          pub, fp = SshKeygen.public_key_from_private(key)
          credential.ssh_public_key = pub
          credential.fingerprint = fp
        else
          credential.secret = params[:token] if params[:token].present?
        end
      rescue SshKeygen::Error => e
        credential.errors.add(:base, "Invalid SSH private key: #{e.message}")
      end

      def set_credential
        @credential = Credential.find(params[:id])
        if @credential.nil? || @credential.owner_id != @current_api_user._id
          render json: { error: "Credential not found" }, status: :not_found
        end
      end
    end
  end
end
