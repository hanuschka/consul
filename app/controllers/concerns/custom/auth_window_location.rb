# Sign-in window on the same page (CON-3642): the page a visitor wants to reach after signing in
# or taking part as a guest in the window. It is kept beside Devise's stored location, because the
# window must tell a path asked for by this window from one left over by an earlier page visit.
module AuthWindowLocation
  extend ActiveSupport::Concern

  private

    def store_intended_path
      session.delete(:auth_window_intended_path) if request.format.js?
      return if params[:intended_path].blank?

      store_location_for(:user, CGI::unescape(params[:intended_path]))
      session[:auth_window_intended_path] = session[stored_location_key_for(:user)] if request.format.js?
    end

    def take_window_intended_path
      session.delete(stored_location_key_for(:user))
      session.delete(:auth_window_intended_path)
    end

    def reload_window_page
      render js: "window.location.reload();"
    end
end
