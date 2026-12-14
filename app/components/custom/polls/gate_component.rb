# frozen_string_literal: true

# What a visitor who cannot answer a poll yet meets (variant B, decided 04.12., see
# galerie/abstimmungen/ENTSCHEIDUNGEN.md): a line in the head of the poll
# (Polls::GateLineComponent) and this window, which opens from the line and when an answer
# is tapped (poll_gate.js). The questions stay readable behind it.
#
# What is in the way (kind) decides what opens:
#   :sign_in  not signed in: no window of its own. The line offers to sign in and to
#             register; it and a tapped answer open the sign-in window (sign_in_params), which
#             also offers what the phase allows besides an account (guest, SMS code)
#   :data     the account lacks the postcode or the date of birth: filled in right here
#             (Users::MissingDataForm), the page is drawn again and the citizen can answer
#   :verify   the phase asks for a verified account or an address of the register: the way
#             to the verification, which leads back to this page
#   :closed   the poll is not for this citizen (place, age, group) or has not begun: the
#             reason, nothing to do
# After the end the card of the end says what applies (polls/_detail_access), not this.
class Polls::GateComponent < ApplicationComponent
  SIGN_IN = %i[not_logged_in guest_not_logged_in].freeze
  VERIFY = %i[not_verified no_registered_address missing_user_data].freeze
  ENDED = %i[phase_expired poll_expired].freeze
  KEYS = "custom.polls.detail.gate"
  DIALOG_ID = "poll-gate"

  attr_reader :poll, :user

  delegate :cannot_answer_callout_text, :strip_links, to: :helpers

  # answerable: what the page already asked (can?(:answer, poll))
  def initialize(poll:, user:, answerable:)
    @poll = poll
    @user = user
    @answerable = answerable
  end

  def render?
    kind.present? && kind != :sign_in
  end

  def kind
    return @kind if defined?(@kind)

    @kind = if reason.blank? || poll.voted_in_booth?(user) || (poll.expired? && reason.in?(ENDED))
              nil
            elsif reason.in?(SIGN_IN)
              :sign_in
            elsif reason == :missing_user_data && fields.any?
              :data
            elsif reason.in?(VERIFY)
              :verify
            else
              :closed
            end
  end

  def reason
    return @reason if defined?(@reason)

    @reason = (poll.reason_for_not_being_answerable_by(user) unless @answerable)
  end

  # The fields the window asks for. What a verified account lacks of the checked data
  # comes through the verification (:verify), not through the window.
  def fields
    @fields ||= phase.missing_user_data_fields(user).select { |field| Users::MissingDataForm.fillable?(user, field) }
  end

  def title
    case kind
    when :data then t("#{KEYS}.title.data")
    when :verify then t("#{KEYS}.title.#{verify_key}")
    else t("#{KEYS}.title.closed")
    end
  end

  # The sentence the administration wrote for this reason. Where the window itself is the
  # way on (the form, the button), its link is only text.
  def text
    sentence = cannot_answer_callout_text(reason, phase)
    kind == :closed ? sentence : strip_links(sentence).html_safe
  end

  def icon
    { data: "fas fa-user-edit", verify: "fas fa-user-check", closed: "fas fa-lock" }[kind]
  end

  # The sign-in window with what the phase allows besides an account. Parameters, not the
  # path: the page asks for them without rendering this window.
  def sign_in_params
    { projekt_phase_id: phase&.id }
  end

  def verify_label
    t("#{KEYS}.action.#{verify_key}")
  end

  # Where the form leads back to without scripts.
  def return_path
    helpers.request.path
  end

  private

    def phase
      poll.projekt_phase
    end

    def verify_key
      reason == :no_registered_address ? "no_registered_address" : "not_verified"
    end
end
