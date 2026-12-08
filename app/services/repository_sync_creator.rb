# Creates a Repository together with its required source Remote and required
# first destination Remote in one call, and reports the webhook URL/secret
# needed to configure the source host's webhook. CouchModel has no
# multi-document transactions (app/models/couch_model.rb), so on any failure
# this manually destroys whatever records it already created — same "no
# orphans" concern RepositoryPurge/UserDeletion guard on the delete side,
# just on create. Shared by Api::V1::RepositorySyncsController and
# CreateRepositorySyncTool so create+validate+rollback can't drift between them.
module RepositorySyncCreator
  Result = Struct.new(:ok?, :repository, :source, :destination, :error)

  module_function

  def call(owner:, name:, source_url:, destination_url:,
           description: nil, webhook_signature_required: nil,
           source_credential_id: nil, destination_credential_id: nil,
           destination_name: nil, sync_mode: nil, confirm_name: nil)
    return failure("Source URL is required") if source_url.blank?
    return failure("Destination URL is required") if destination_url.blank?

    if (err = credential_error(owner, source_credential_id, "Source"))
      return failure(err)
    end
    if (err = credential_error(owner, destination_credential_id, "Destination"))
      return failure(err)
    end

    repository = Repository.new(
      owner_id: owner._id, name: name, description: description,
      webhook_signature_required: webhook_signature_required,
    )
    if sync_mode.present? && (error = repository.change_sync_mode(sync_mode, confirm_name: confirm_name))
      return failure(error)
    end
    return failure(repository.errors.full_messages.to_sentence) unless repository.save

    source = Remote.new(
      owner_id: owner._id, repository_id: repository._id, role: "source",
      name: "source", url: source_url, credential_id: source_credential_id.presence,
    )
    unless source.save
      repository.destroy
      return failure(source.errors.full_messages.to_sentence)
    end

    destination = Remote.new(
      owner_id: owner._id, repository_id: repository._id, role: "destination",
      name: destination_name.presence || "destination",
      url: destination_url, credential_id: destination_credential_id.presence,
    )
    unless destination.save
      source.destroy
      repository.destroy
      return failure(destination.errors.full_messages.to_sentence)
    end

    repository.source_remote_id = source._id
    repository.destination_remote_ids = (repository.destination_remote_ids + [destination._id]).uniq
    unless repository.save
      destination.destroy
      source.destroy
      repository.destroy
      return failure(repository.errors.full_messages.to_sentence)
    end

    repository.audit_sync_mode_change("additive", actor: owner)
    Result.new(true, repository, source, destination, nil)
  end

  # Shared response shape for both entry points. Deliberately NOT merged into
  # Repository#public_attributes — that method is reused by list_repositories/
  # get_repository/update_repository too, so adding webhook_secret there would
  # leak it into every read response, not just this one-time create response.
  def present(result)
    repository = result.repository
    {
      "repository" => repository.public_attributes,
      "source" => result.source.public_attributes,
      "destination" => result.destination.public_attributes,
      "webhook_url" => "#{Gitsalin.config.base_url}/webhooks/#{repository.webhook_token}",
      "webhook_secret" => repository.webhook_secret,
    }
  end

  def failure(message)
    Result.new(false, nil, nil, nil, message)
  end
  private_class_method :failure

  # credential_id is optional and, per Remote's own validations, ungoverned —
  # nothing today checks a supplied credential_id actually belongs to the
  # caller. Close that gap once, here, instead of in both callers.
  def credential_error(owner, credential_id, label)
    return nil if credential_id.blank?
    credential = Credential.find(credential_id)
    return "#{label} credential not found" if credential.nil? || credential.owner_id != owner._id
    nil
  end
  private_class_method :credential_error
end
