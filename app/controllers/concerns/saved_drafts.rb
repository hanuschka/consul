# Putting a contribution aside and finishing it later, the same for proposals and budget proposals.
# The controller names its resource (saved_draft, find_saved_draft, saved_draft_params) and brings
# the answers it gives to a submission anyway.
module SavedDrafts
  extend ActiveSupport::Concern

  ACTIONS = [:edit_draft, :submit_draft, :destroy_draft].freeze

  included do
    before_action :find_saved_draft, only: ACTIONS
  end

  def edit_draft
    return render_read_only_draft if !saved_draft.draft_submittable?

    # The form starts over: a check that ran on an earlier text must not go on here.
    saved_draft.similar_contributions_check_status = nil
    render_new_form
  end

  def submit_draft
    saved_draft.without_change_history do
      saved_draft.assign_attributes(saved_draft_params)

      if save_as_draft_requested?
        store_draft(saved_draft)
      elsif !saved_draft.draft_submittable?
        keep_refused_draft
      else
        hand_in(saved_draft)
      end
    end
  end

  def destroy_draft
    saved_draft.delete_saved_draft!

    redirect_to account_drafts_path, notice: t("custom.saved_drafts.deleted")
  end

  private

    def save_as_draft_requested?
      params[:save_as_draft].present?
    end

    # The switch of the phase decides about new drafts only: whoever has one can finish it.
    def create_draft(resource)
      return store_draft(resource) if saving_drafts_offered?(resource.projekt_phase)

      flash.now[:alert] = t("custom.saved_drafts.not_offered")
      render_new_form
    end

    def saving_drafts_offered?(projekt_phase)
      helpers.saving_drafts_offered?(projekt_phase)
    end

    def store_draft(resource)
      return respond_with_invalid_resource if !resource.save_as_draft

      redirect_to account_drafts_path, notice: draft_saved_notice(resource)
    end

    def draft_saved_notice(resource)
      deadline = resource.projekt_phase&.submission_deadline_label
      return t("custom.saved_drafts.saved_without_deadline") if deadline.blank?

      t("custom.saved_drafts.saved", deadline: deadline)
    end

    # Whoever sends it in too late does not lose what was written since the last time.
    def keep_refused_draft
      saved_draft.save_as_draft
      flash[:alert] = t("custom.saved_drafts.refused")

      respond_to do |format|
        format.html { redirect_to saved_draft_url }
        format.json { render json: { status: "failed", redirect_url: saved_draft_url } }
      end
    end

    def hand_in(resource)
      if resource.invalid?(:create) || !link_on_behalf_of_account(resource)
        return respond_with_invalid_resource
      end

      if similar_contributions_check_requested?(resource.projekt_phase)
        return respond_with_invalid_resource if !start_similar_contributions_check(resource)

        return respond_with_started_check
      end

      return respond_with_invalid_resource if !resource.save

      publish_checked_resource
      respond_with_published_resource
    end

    # Publishing past the form is only for a draft whose text has passed it: the similarity
    # check leaves its status behind.
    def unchecked_saved_draft?(resource)
      resource.saved_draft? && resource.similar_contributions_check_status.blank?
    end

    def render_read_only_draft
      projekt = saved_draft.projekt_phase&.projekt
      resolve_landing_page_for_projekt(projekt) if projekt.present?

      render "custom/saved_drafts/show", locals: { resource: saved_draft }
    end

    def account_drafts_path
      account_path(anchor: Users::Account::DraftsComponent::ANCHOR)
    end

    def saved_draft_url
      helpers.edit_saved_draft_path(saved_draft)
    end
end
