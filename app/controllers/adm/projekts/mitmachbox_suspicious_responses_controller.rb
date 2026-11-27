# Removes the extra responses of the suspicious duplicates shown on the
# results tab. The platform finds the groups itself and keeps the first
# response of each; the request carries no ids. Behind the phase's update
# right, and back to the results tab with the filter kept.
class Adm::Projekts::MitmachboxSuspiciousResponsesController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxPhaseScoped

  I18N_SCOPE = Adm::Projekts::MitmachboxResultsHelper::SUSPICIOUS_I18N_SCOPE

  def destroy
    # Authorized per phase by the concern; there is no record scope here.
    skip_policy_scope
    survey_id = @projekt_phase.mitmachbox_survey_id
    removed = mitmachbox_client.suspicious_responses.remove(survey_id)["removed"].to_i
    Mitmachbox::ResultsCache.expire(survey_id)

    redirect_to results_tab_path, notice: t("#{I18N_SCOPE}.removed", count: removed, n: removed)
  rescue Mitmachbox::Error => e
    redirect_to results_tab_path, alert: removal_failed_text(e)
  end

  private

    # The tab with the filter of the page the button sat on.
    def results_tab_path
      mitmachbox_results_adm_projekts_phase_path(@projekt_phase, Mitmachbox::ResultsFilter.from_params(params).to_h)
    end

    # Errors outside destroy's own rescue (none expected) go to the results
    # tab, whose GET renders an API error inline.
    def mitmachbox_error_redirect_path
      results_tab_path
    end

    # A survey in no project of this instance has its own sentence. Anything
    # else: the fixed sentence plus the matching error text, but never the
    # platform's free message, which a validation or conflict error carries.
    def removal_failed_text(error)
      return mitmachbox_error_message(error) if error.api_code == "foreign_project"

      failed = t("#{I18N_SCOPE}.failed")
      return failed if error.is_a?(Mitmachbox::ValidationError) || error.is_a?(Mitmachbox::ConflictError)

      "#{failed} #{mitmachbox_error_message(error)}"
    end
end
