# frozen_string_literal: true

# The line in the head of a poll for a visitor who cannot answer yet: what is in the way and
# the steps that help. A visitor signs in in the sign-in window (auth_window.js) or registers
# on the page of the registration; what the account lacks is filled in in the window of
# Polls::GateComponent; the verification is a page of its own. Where nothing helps, the line
# gives the reason the administration wrote.
class Polls::GateLineComponent < Polls::GateComponent
  Action = Struct.new(:text, :url, :html_class, :aria, keyword_init: true)

  def render?
    kind.present?
  end

  def line
    case kind
    when :sign_in then t("#{KEYS}.line.sign_in")
    when :data then t("#{KEYS}.line.data")
    when :verify then t("#{KEYS}.line.#{verify_key}")
    else text
    end
  end

  def actions
    case kind
    when :sign_in
      [Action.new(text: t("custom.polls.detail.access.sign_in"), url: new_user_session_path(sign_in_params),
                  html_class: "js-auth-window"),
       Action.new(text: t("custom.polls.detail.access.sign_up"), url: new_user_registration_path)]
    when :data
      [Action.new(text: t("#{KEYS}.action.data"), url: verification_path, html_class: "js-poll-gate-open",
                  aria: { haspopup: "dialog", controls: DIALOG_ID })]
    when :verify
      [Action.new(text: verify_label, url: verification_path)]
    else
      []
    end
  end

  def action_options(action)
    { class: ["dt-poll-gate-line--action", action.html_class].compact.join(" "), aria: action.aria }.compact
  end
end
