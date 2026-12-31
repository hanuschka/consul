# The drafts of the account: what its owner put aside to finish and hand in later.
class Users::Account::DraftsComponent < ApplicationComponent
  ANCHOR = "meine-entwuerfe".freeze

  delegate :edit_saved_draft_path, :destroy_saved_draft_path, to: :helpers

  def initialize(user:)
    @user = user
  end

  def render?
    drafts.any?
  end

  # A draft past its time waits for the nightly job and is not shown any more.
  def drafts
    @drafts ||= [::Proposal, ::Budget::Investment]
      .flat_map { |resource_class| resource_class.saved_drafts.where(author: @user).to_a }
      .reject(&:draft_expired?)
      .sort_by(&:saved_as_draft_at)
      .reverse
  end

  # Handing in needs the consent, so it leads to the end of the form.
  def submit_path(draft)
    "#{edit_saved_draft_path(draft)}#sheet_field_terms"
  end

  def projekt_name(draft)
    draft.draft_phase.projekt&.name
  end

  def state_text(draft, submittable:)
    if draft.draft_deadline_passed?
      t("custom.saved_drafts.list.overdue", date: long_date(draft.draft_kept_until))
    elsif !submittable
      t("custom.saved_drafts.list.not_submittable")
    elsif draft.draft_phase.submission_deadline_label.present?
      t("custom.saved_drafts.list.submit_until", deadline: draft.draft_phase.submission_deadline_label)
    end
  end

  def long_date(date)
    l(date.to_date, format: :long)
  end

  # Every row has the same actions: a screen reader hears which draft they belong to.
  def action_label(key, draft)
    safe_join([t("custom.saved_drafts.list.#{key}"), tag.span(": #{draft.title}", class: "show-for-sr")])
  end
end
