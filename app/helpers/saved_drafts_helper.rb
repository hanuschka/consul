module SavedDraftsHelper
  # Only for whoever has an account: the draft waits there.
  def saving_drafts_offered?(projekt_phase)
    current_user.present? && !current_user.guest? &&
      projekt_phase.present? && projekt_phase_feature?(projekt_phase, "form.allow_drafts")
  end

  def edit_saved_draft_path(resource)
    if resource.is_a?(Budget::Investment)
      edit_draft_budget_investment_path(resource.budget, resource)
    else
      edit_draft_proposal_path(resource)
    end
  end

  def submit_saved_draft_path(resource)
    if resource.is_a?(Budget::Investment)
      submit_draft_budget_investment_path(resource.budget, resource)
    else
      submit_draft_proposal_path(resource)
    end
  end

  def destroy_saved_draft_path(resource)
    if resource.is_a?(Budget::Investment)
      destroy_draft_budget_investment_path(resource.budget, resource)
    else
      destroy_draft_proposal_path(resource)
    end
  end
end
