# Deletes a user and everything they own, with the security-critical guards
# (never delete yourself, never delete the last admin). Shared by the web admin
# UI and the admin API so the two entry points can't drift apart.
module UserDeletion
  Result = Struct.new(:ok?, :error)

  module_function

  def call(user, actor:)
    return Result.new(false, "You can't delete your own account.") if user._id == actor._id
    return Result.new(false, "Can't delete the last admin.") if user.admin? && User.admins.count <= 1

    Repository.for_owner(user._id).each { |repo| RepositoryPurge.call(repo) }
    Credential.for_owner(user._id).each(&:destroy)
    ApiKey.for_owner(user._id).each(&:destroy)
    user.destroy
    Result.new(true, nil)
  end
end
