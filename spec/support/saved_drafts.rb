# A phase that offers drafts and the drafts in it, the same for proposals and budget proposals.
module SavedDraftsHelpers
  KINDS = { "a proposal" => :proposal, "a budget proposal" => :budget_investment }.freeze

  def draft_phase_for(kind, offered: true, ends_on: 10.days.from_now.to_date)
    phase = kind == :proposal ? draft_proposal_phase(ends_on) : draft_budget_phase(ends_on)
    phase.projekt.update!(activated: true)
    switch_phase_feature(phase, "form.allow_drafts", offered)
    switch_phase_feature(phase, "form.allow_attached_image", true)

    phase
  end

  def switch_phase_feature(phase, feature, active)
    phase.settings.find_or_initialize_by(key: "feature.#{feature}").update!(value: active ? "active" : "")
  end

  def end_submissions(phase, on:)
    if phase.is_a?(ProjektPhase::BudgetPhase)
      phase.budget.phases.accepting.update_columns(starts_at: 3.months.ago, ends_at: on&.end_of_day)
    else
      phase.update_columns(start_date: 3.months.ago, end_date: on)
    end
  end

  def saved_draft(phase, author: create(:user), **attributes)
    entry = { author: author, title: "A bench by the river",
description: "Somewhere to sit." }.merge(attributes)
    record = build(draft_factory(phase), **draft_place(phase), **entry)
    record.published_at = nil if record.is_a?(Proposal)
    record.save_as_draft || raise(record.errors.full_messages.to_sentence)

    record.class.saved_drafts.find(record.id)
  end

  # Where a contribution of the phase belongs, as attributes for its factory.
  def draft_place(phase)
    return { projekt_phase: phase } if !phase.is_a?(ProjektPhase::BudgetPhase)

    { budget: phase.budget, heading: phase.budget.heading }
  end

  private

    def draft_factory(phase)
      phase.is_a?(ProjektPhase::BudgetPhase) ? :budget_investment : :proposal
    end

    def draft_proposal_phase(ends_on)
      create(:proposal_phase, active: true, start_date: 3.months.ago, end_date: ends_on)
    end

    def draft_budget_phase(ends_on)
      phase = create(:budget, :with_heading, :accepting_now).projekt_phase
      switch_phase_feature(phase, "resource.users_can_create_investment_proposals", true)
      end_submissions(phase, on: ends_on)

      phase.reload
    end
end

RSpec.configure { |config| config.include SavedDraftsHelpers, :saved_drafts }
