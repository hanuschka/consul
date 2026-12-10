class Users::SessionsController < Devise::SessionsController
  respond_to :js

  # Before Devise's own filters: those redirect a signed-in session to the start page, which a
  # request from the sign-in window (auth_window.js) would follow instead of the visitor.
  prepend_before_action :reload_signed_in_window, only: [:new, :create]

  def new
    session.delete(:auth_window_intended_path) if request.format.js?

    if params[:intended_path].present?
      store_location_for(:user, CGI::unescape(params[:intended_path]))
      session[:auth_window_intended_path] = session[stored_location_key_for(:user)] if request.format.js?
    end

    # The phase the visitor wants to take part in: the window offers its other ways (guest, SMS code).
    @auth_window_phase = ProjektPhase.find_by(id: params[:projekt_phase_id]) if request.format.js?

    super
  end

  # In the window the answer is create.js.erb; a failed sign-in is left to Devise, which
  # answers a request from a script with 401 and its message as the body.
  def create
    super do
      if request.format.js?
        @redirect_path = session.delete(:auth_window_intended_path)
        session.delete(stored_location_key_for(:user))
      end
    end
  end

  def destroy
    @stored_location = stored_location_for(:user)

    super
  end

  private

    def reload_signed_in_window
      return unless request.format.js? && warden.authenticated?(:user)

      render js: "window.location.reload();"
    end

    def after_sign_out_path_for(resource)
      @stored_location.present? && !@stored_location.match("management") ? @stored_location : super
    end

    def verifying_via_email?
      return false if resource.blank?

      stored_path = session[stored_location_key_for(resource)] || ""
      stored_path[0..5] == "/email"
    end
end
