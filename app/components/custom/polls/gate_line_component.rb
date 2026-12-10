# frozen_string_literal: true

# The line in the head of a poll for a visitor who cannot answer yet: what is in the way and
# the step that helps. The step opens the window of Polls::GateComponent (sign in, fill in
# what the account lacks) or leads to the verification; where nothing helps, the line gives
# the reason the administration wrote.
class Polls::GateLineComponent < Polls::GateComponent
  Action = Struct.new(:text, :url, :popup, keyword_init: true)

  def line
    case kind
    when :sign_in then t("#{KEYS}.line.sign_in")
    when :data then t("#{KEYS}.line.data")
    when :verify then t("#{KEYS}.line.#{verify_key}")
    else text
    end
  end

  def action
    case kind
    when :sign_in
      Action.new(text: t("custom.polls.detail.access.sign_in"), url: new_user_session_path, popup: true)
    when :data
      Action.new(text: t("#{KEYS}.action.data"), url: verification_path, popup: true)
    when :verify
      Action.new(text: verify_label, url: verification_path, popup: false)
    end
  end

  def action_options
    return { class: "dt-poll-gate-line--action" } unless action.popup

    { class: "dt-poll-gate-line--action js-poll-gate-open", aria: { haspopup: "dialog", controls: DIALOG_ID } }
  end
end
