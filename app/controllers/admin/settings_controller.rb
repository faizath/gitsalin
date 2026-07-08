# Admin instance settings — currently the open-registration toggle (PRD/01 FR-071).
module Admin
  class SettingsController < BaseController
    # Enable/disable open registration by flipping the singleton policy between
    # "open" and "invite_only". Sent as enabled=true|false from the users page.
    def registration
      setting = InstanceSetting.current
      enable = params[:enabled] == "true"
      setting.registration_policy = enable ? "open" : "invite_only"
      setting.save
      AuditEvent.record(actor: current_user, action: "instance.registration_updated", request: request,
                        metadata: { "registration_policy" => setting.registration_policy })
      redirect_to admin_users_path, notice: "Registration #{enable ? 'enabled' : 'disabled'}."
    end
  end
end
