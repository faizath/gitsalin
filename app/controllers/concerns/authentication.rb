# Session-based authentication for the CouchDB-backed User model (PRD/06 §5).
# No Devise/ActiveRecord — uses Rails' signed/encrypted cookie session.
module Authentication
  extend ActiveSupport::Concern

  included do
    helper_method :current_user, :logged_in?
  end

  private

  def current_user
    return @current_user if defined?(@current_user)
    @current_user =
      if (id = session[:user_id])
        user = User.find(id)
        user if user&.active?
      end
  end

  def logged_in?
    current_user.present?
  end

  def login!(user)
    reset_session # prevent session fixation
    session[:user_id] = user._id
    @current_user = user
  end

  def logout!
    reset_session
    @current_user = nil
  end

  # Before-action guard for pages that require a signed-in user.
  def require_login
    return if logged_in?
    redirect_to login_path, alert: "Please sign in to continue."
  end

  # Before-action guard for admin-only pages (PRD/01 FR-004).
  def require_admin
    return if current_user&.admin?
    redirect_to dashboard_path, alert: "Admins only."
  end
end
