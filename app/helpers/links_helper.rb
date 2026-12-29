module LinksHelper
  def render_destroy_element_link(builder, element)
    link_to_remove_association element.new_record? ? t("links.form.cancel_button") :
                                                     t("links.form.delete_button"),
                                                     builder, class: "delete remove-element"
  end

  # In the new design the link opens the sign-in window on the same page (auth_window.js);
  # without JavaScript and in the old design it leads to the sign-in page. With projekt_phase
  # the window also offers what that phase allows besides an account (guest, SMS code).
  def link_to_signin(options = {})
    options = options.dup
    projekt_phase = options.delete(:projekt_phase)
    query_params = options.slice(*query_params_keys)
    query_params[:projekt_phase_id] = projekt_phase.id if projekt_phase && Setting.new_design_enabled?
    options = options.delete_if { |key, _| query_params_keys.include?(key) }
    link_to t("users.signin"), new_user_session_path(query_params), auth_window_class(options)
  end

  def link_to_signup(options = {})
    query_params = options.slice(*query_params_keys)
    options = options.delete_if { |key, _| query_params_keys.include?(key) }
    link_to t("users.signup"), new_user_registration_path(query_params), options
  end

  def link_to_verify_account
    link_to t("users.verify_account"), verification_path
  end

  # One click makes the visitor a guest and leads back, without a form and without the window.
  def link_to_guest_signin(options = {})
    options = options.dup
    query_params = options.slice(*query_params_keys)
    options = options.delete_if { |key, _| query_params_keys.include?(key) }
    link_to t("custom.shared.participate_as_guest"), new_guest_user_registration_path(query_params),
            options.merge(rel: "nofollow")
  end

  # The last line of the sign-in window: what the phase offers besides an account.
  # intended_path is the plain path; the links carry it escaped, as the notes do.
  def auth_window_other_ways(projekt_phase, intended_path: nil)
    return [] if projekt_phase.blank?

    options = intended_path.present? ? { intended_path: CGI.escape(intended_path) } : {}

    [
      (link_to_guest_signin(options) if projekt_phase.guest_participation?),
      link_to_sms_signin(options.merge(projekt_phase: projekt_phase))
    ].compact
  end

  def link_to_sms_signin(options = {})
    options = options.dup
    projekt_phase = options.delete(:projekt_phase)
    return unless projekt_phase&.feature?("general.sms_login")
    return if projekt_phase.user_status == "verified"

    query_params = options.slice(*query_params_keys).merge(projekt_phase_id: projekt_phase.id)
    options = options.delete_if { |key, _| query_params_keys.include?(key) }
    options[:class] = [options[:class], "js-sms-sign-in"].compact.join(" ")
    t("sms_sign_in.hint.text_html",
      link: link_to(t("sms_sign_in.hint.link"), new_sms_sign_in_path(query_params), options))
  end

  # In the new design an account that may fill in what the phase asks for (the postcode, the
  # date of birth) does so in the window on the page of the note; everything else goes to the
  # verification.
  def link_to_enter_missing_user_data(projekt_phase: nil)
    text = t("custom.shared.enter_missing_user_data")

    if missing_data_window?(projekt_phase)
      link_to text, missing_data_account_path(projekt_phase_id: projekt_phase.id), class: "js-auth-window"
    else
      link_to text, verification_path
    end
  end

  def query_params_keys
    [:intended_path]
  end

  private

    def auth_window_class(options)
      return options unless Setting.new_design_enabled?

      options.merge(class: [options[:class], "js-auth-window"].compact.join(" "))
    end

    def missing_data_window?(projekt_phase)
      user = current_user
      return false unless Setting.new_design_enabled? && projekt_phase && user.present? && !user.guest?

      projekt_phase.missing_user_data_fields(user)
                   .any? { |field| Users::MissingDataForm.fillable?(user, field) }
    end
end
