# frozen_string_literal: true

# How far a citizen has come through a poll: the questions of their own path they
# have answered in full, out of how many that path holds. It stands in the card of
# the side column and in the slim bar at the lower edge of a phone, and both are
# drawn again after every answer (polls/questions/answers.js.erb), so they never
# disagree.
#
# The path is the one Polls::BallotTraversalQuery walks, so a branch the citizen
# took counts as it does for the wizard. Where a poll can branch the total is not
# known in advance; the line then says only how many are answered and the bar is
# read against the path as it stands.
class Polls::ProgressComponent < ApplicationComponent
  # So many mandatory questions the side card lists at most.
  LISTED = 6

  attr_reader :poll, :user

  # order_seed: the participant order the page walks in (PollsHelper#poll_participant_order_seed)
  # compact:    the short line for the bar at the lower edge of a phone
  def initialize(poll:, user:, order_seed: nil, compact: false)
    @poll = poll
    @user = user
    @order_seed = order_seed
    @compact = compact
  end

  def render?
    user.present? && total.positive?
  end

  def compact?
    @compact
  end

  def answered
    @answered ||= begin
      owed = traversal.owed_questions.map(&:id).to_set

      traversal.path.count do |root|
        ([root] + root.nested_questions.to_a).none? { |question| owed.include?(question.id) }
      end
    end
  end

  def total
    @total ||= traversal.path.size
  end

  def share
    [(answered * 100.0 / total).round, 100].min
  end

  def line
    if branching?
      t("custom.polls.detail.progress.answered_open", count: answered)
    elsif compact?
      t("custom.polls.detail.progress.answered_short", answered: answered, total: total)
    else
      t("custom.polls.detail.progress.answered_of_html", answered: answered, total: total)
    end
  end

  def bar_label
    t("custom.polls.detail.progress.bar_label", answered: answered, total: total)
  end

  # Whether the questions a citizen is asked depend on their answers: an option that
  # names the question after it or ends the ballot, or a question cloned per option of
  # another one. Only then is "of N" a guess.
  def branching?
    return @branching if defined?(@branching)

    question_ids = poll.questions.ids

    @branching =
      ::Poll::Question::Answer.where(question_id: question_ids)
                              .where("next_question_id IS NOT NULL OR terminates_poll = ?", true)
                              .exists? ||
      poll.questions.where.not(contextualize_by_poll_question_id: nil).exists?
  end

  # The mandatory questions of the path, as the side card lists them with a mark and a
  # link each: a checklist like the one beside the proposal form. A bundle is listed
  # under its heading. Only in the list: in the wizard the question asked is the only
  # one on screen.
  def mandatory
    return [] if compact? || poll.in_wizard_mode?

    @mandatory ||= traversal.path.select do |root|
      ([root] + root.nested_questions.to_a).any?(&:answer_mandatory?)
    end
  end

  # Those of them still open.
  def open_mandatory
    return [] if compact? || poll.in_wizard_mode?

    @open_mandatory ||= begin
      owed = traversal.owed_questions.select(&:answer_mandatory?).map(&:id).to_set

      traversal.path.select do |root|
        ([root] + root.nested_questions.to_a).any? { |question| owed.include?(question.id) }
      end
    end
  end

  def open?(question)
    open_mandatory.include?(question)
  end

  # What the card lists: every mandatory question while they are few, so the citizen
  # sees them get their tick; with many only those still open, and of them the first.
  def listed_mandatory
    @listed_mandatory ||= (mandatory.size > LISTED ? open_mandatory : mandatory).first(LISTED)
  end

  def unlisted_open
    (open_mandatory - listed_mandatory).size
  end

  def mandatory_title
    if open_mandatory.any?
      t("custom.polls.detail.progress.open", count: open_mandatory.size)
    else
      t("custom.polls.detail.progress.open_none")
    end
  end

  def anchor_for(question)
    "##{ActionView::RecordIdentifier.dom_id(question)}"
  end

  private

    def traversal
      @traversal ||= ::Polls::BallotTraversalQuery.for(
        poll: poll, user: user, order_seed: @order_seed
      )
    end
end
