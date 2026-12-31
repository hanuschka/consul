# A contribution its author put aside to finish and hand in later. It is stored behind the draft
# default scope like the drafts of the similarity check and the AI flow, and saved_as_draft_at is
# what tells it apart from them: those are leftovers of a submission, this one is kept on purpose.
module SavableAsDraft
  extend ActiveSupport::Concern

  REMINDED_BEFORE_DEADLINE = 3.days
  KEPT_AFTER_DEADLINE = 30.days

  included do
    scope :saved_drafts, -> {
      unscope(where: :draft).where(draft: true).where.not(saved_as_draft_at: nil)
    }

    # The account mail of a contribution filed for somebody else follows its creation. A draft has
    # been created long before the author is named, so for it the change of the author counts.
    after_update_commit -> { deliver_on_behalf_of_account_mail },
                        if: -> { saved_draft? && saved_change_to_author_id? }
  end

  def saved_draft?
    draft && saved_as_draft_at.present?
  end

  # Only the title is asked for: everything else is checked when the contribution is handed in.
  # An earlier run of the similarity check no longer speaks for the text.
  def save_as_draft
    self.draft = true
    self.saved_as_draft_at = Time.current
    self.similar_contributions_check_status = nil

    without_change_history { save(context: :draft) }
  end

  # The phase is asked past its default scope: a phase that was hidden keeps its deadline, so its
  # drafts are still cleared away.
  def draft_phase
    @draft_phase ||= projekt_phase || ::ProjektPhase.with_hidden.find_by(id: draft_phase_id)
  end

  def draft_deadline
    draft_phase&.submission_deadline
  end

  def draft_deadline_passed?
    draft_deadline.present? && draft_deadline <= Time.current
  end

  # The last day the draft can still be read.
  def draft_kept_until
    (draft_deadline + KEPT_AFTER_DEADLINE - 1.second).to_date if draft_deadline.present?
  end

  def draft_expired?
    return true if draft_phase.blank?

    draft_deadline.present? && draft_deadline + KEPT_AFTER_DEADLINE <= Time.current
  end

  # May the author hand it in as things stand?
  def draft_submittable?
    return false if projekt_phase.blank? || projekt_phase.projekt.blank? || draft_deadline_passed?
    return projekt_phase.selectable_by?(author) if !is_a?(::Budget::Investment)

    ::Ability.new(author).can?(:create, ::Budget::Investment.new(budget: budget)) &&
      projekt_phase.permission_problem(author, location: :new_button_component).blank?
  end

  # Counted in days, so a run of the job that starts a little later still finds it. A run that
  # was missed is made up for the next day.
  def draft_reminder_due?
    return false if !saved_draft? || draft_reminder_sent_at.present?
    return false if draft_deadline.blank? || author&.email.blank?

    last_day = (draft_deadline - 1.second).to_date
    last_day - REMINDED_BEFORE_DEADLINE <= Date.current && draft_submittable?
  end

  # For good, not hidden: nobody but the author ever saw it.
  def delete_saved_draft!
    transaction do
      drafts_community = community

      without_change_history { really_destroy! }
      drafts_community&.destroy!
    end
  end

  # What the author changes before handing in is nobody's business afterwards.
  def without_change_history(&block)
    audited_classes = [self.class, self.class.translation_class]
    audited_classes.select! { |klass| klass.respond_to?(:without_auditing) }

    audited_classes.reduce(block) { |inner, klass| -> { klass.without_auditing(&inner) } }.call
  end

  private

    def draft_phase_id
      is_a?(::Budget::Investment) ? budget&.projekt_phase_id : projekt_phase_id
    end
end
