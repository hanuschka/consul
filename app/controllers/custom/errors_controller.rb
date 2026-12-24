# frozen_string_literal: true

# Answers a request that ended in an error (config.exceptions_app): the error page inside the
# platform, with menu and footer, in the language of the visitor. Rails hands the request over
# with the status as its path ("/404"). Whatever goes wrong while that page is built ends in
# the static file of public/, which needs nothing of the platform.
class ErrorsController < ApplicationController
  STATIC_PAGES = { 403 => "403", 404 => "404", 422 => "422" }.freeze
  RELOAD_NOTE = <<~HTML.html_safe
    <!DOCTYPE html>
    <html><head>
      <meta name="turbolinks-visit-control" content="reload">
      <meta name="turbolinks-cache-control" content="no-cache">
    </head><body></body></html>
  HTML

  skip_forgery_protection
  skip_authorization_check
  skip_before_action :ensure_signup_complete, :set_return_url, :sanitize_pagination_params,
                     :normalize_tags_param, :sanitize_html_params
  prepend_before_action :forget_failed_route
  rescue_from StandardError, with: :static_page
  helper_method :current_path_with_query_params

  def show
    if turbolinks_visit?
      render html: RELOAD_NOTE, layout: false
    elsif page_request?
      render "errors/show", status: status_code, formats: [:html]
    elsif json_request?
      render json: { status: status_code, error: Rack::Utils::HTTP_STATUS_CODES.fetch(status_code, "Error") },
             status: status_code
    else
      head status_code
    end
  end

  private

    def current_path_with_query_params(query_parameters)
      path = request.original_fullpath.split("?").first.sub(%r{\A/+}, "/")
      "#{path}?#{request.query_parameters.merge(query_parameters).to_query}"
    end

    def status_code
      @status_code ||= begin
        code = request.path_info.delete_prefix("/").to_i
        code.between?(400, 599) ? code : 500
      end
    end

    # The request still carries the controller and action it was meant for.
    def forget_failed_route
      request.path_parameters = { controller: "errors", action: "show" }
    end

    # Turbolinks shows a failed answer by swapping the whole document, which runs every script
    # of the page a second time. Its own request therefore gets the note to load the page anew:
    # the browser then asks again and gets the page with the right status.
    def turbolinks_visit?
      request.get? && request.headers["Turbolinks-Referrer"].present?
    end

    # A person gets the page, a missing picture or script the bare status: a browser that
    # opens an address asks for HTML, whatever the address ends in.
    def page_request?
      return false if request.xhr?

      accept = request.headers["Accept"].to_s
      return true if accept.include?("text/html")

      (accept.blank? || accept.include?("*/*")) && (requested_type.nil? || requested_type.html?)
    end

    def json_request?
      requested_type&.json? || request.headers["Accept"].to_s.include?("application/json")
    end

    # The type the address asked for (".png", ".json"), read from the address that failed.
    def requested_type
      return @requested_type if defined?(@requested_type)

      extension = File.extname(request.original_fullpath.split("?").first.to_s).delete_prefix(".")
      @requested_type = Mime::Type.lookup_by_extension(extension)
    end

    def static_page(exception)
      Rails.logger.error("Error page failed with #{exception.class}: #{exception.message}")
      Sentry.capture_exception(exception)

      self.response_body = nil
      name = STATIC_PAGES.fetch(status_code) { status_code >= 500 ? "500" : "404" }
      render file: Rails.public_path.join("#{name}.html"), status: status_code, layout: false,
             content_type: "text/html"
    end
end
