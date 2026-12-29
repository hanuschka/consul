class Adm::LandingPages::BaseController < Adm::BaseController
  before_action :verify_landing_page_manager

  rescue_from Pundit::NotAuthorizedError do |exception|
    handle_not_authorized(exception, landing_page_role? ? adm_landing_pages_root_path : root_path)
  end

  private

    def verify_landing_page_manager
      raise Pundit::NotAuthorizedError unless landing_page_role?
    end

    def landing_page_role?
      current_user&.landing_page_manager? || current_user&.administrator?
    end
end
