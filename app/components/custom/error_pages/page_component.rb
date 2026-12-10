# frozen_string_literal: true

# The page that says "this did not work": a drawing of what happened, a friendly sentence and
# the way on. Used for a request that ended in an error (ErrorsController, with the number
# small below, for support) and for a project that is not public (custom/pages/forbidden).
# The static files of public/ (403, 404, 422, 500) show the same drawings as the fallback.
# Decision: product-management/consul/design/galerie/fehlerseiten (05.12.2026).
class ErrorPages::PageComponent < ApplicationComponent
  KINDS = { 400 => :unprocessable, 401 => :forbidden, 403 => :forbidden, 422 => :unprocessable }.freeze
  DRAWINGS = { restricted: "forbidden" }.freeze
  DRAWINGS_PATH = Rails.root.join("app/assets/images/custom/error_pages")

  attr_reader :status, :kind, :note

  # status: the number of the error. kind: only for a page that is no error (:restricted).
  # note: a further line below the text.
  def initialize(status: nil, kind: nil, note: nil)
    @status = status
    @kind = kind || KINDS.fetch(status) { status >= 500 ? :internal : :not_found }
    @note = note
  end

  # Also read before the page is rendered, for the title of the browser tab.
  def title
    I18n.t("custom.error_pages.#{kind}.title")
  end

  def text
    sentences = [t("custom.error_pages.#{kind}.text")]
    sentences << t("custom.error_pages.#{kind}.text_guest") if guest_sentence?
    sentences.join(" ")
  end

  # A file of the repository, written into the page so it takes the colour of the instance.
  def drawing
    DRAWINGS_PATH.join("#{DRAWINGS.fetch(kind, kind)}.svg").read.html_safe
  end

  # Label and address of each way on; the first is the main one.
  def actions
    case kind
    when :internal then [reload || back, home]
    when :not_found then [home, back]
    when :forbidden then [sign_in, home]
    when :restricted then [sign_in, sign_up, home]
    else [back, home]
    end.compact
  end

  private

    def guest_sentence?
      !signed_in? && kind.in?([:forbidden, :restricted])
    end

    # A guest of the platform (a session without an account) is not signed in.
    def signed_in?
      current_user.present? && !current_user.guest?
    end

    def home
      [t("custom.error_pages.actions.home"), root_path]
    end

    # Loading a page again is safe, sending a form again is not.
    def reload
      [t("custom.error_pages.actions.reload"), request.original_fullpath] if request.get?
    end

    def back
      [t("custom.error_pages.actions.back"), back_path] if back_path
    end

    def sign_in
      [t("custom.error_pages.actions.sign_in"), new_user_session_path] unless signed_in?
    end

    def sign_up
      [t("custom.error_pages.actions.sign_up"), new_user_registration_path] unless signed_in?
    end

    # The page the visitor came from, if it is a page of this platform other than this one
    # and the home page, which has a way of its own.
    def back_path
      return @back_path if defined?(@back_path)

      @back_path = begin
        referer = URI.parse(request.referer.to_s)
        path = referer.request_uri if referer.is_a?(URI::HTTP) && referer.host == request.host
        path unless path.in?([request.original_fullpath, root_path])
      rescue URI::InvalidURIError
        nil
      end
    end
end
