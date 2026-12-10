# Removes the extra responses of the suspicious duplicates shown on the
# results tab. The platform finds the groups itself and keeps the first
# response of each; the request carries no ids. Behind the phase's update
# right, and back to the results tab with the filter kept.
class Adm::Projekts::MitmachboxSuspiciousResponsesController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxPhaseScoped

  I18N_SCOPE = Adm::Projekts::MitmachboxResultsHelper::SUSPICIOUS_I18N_SCOPE

  def destroy
    survey_id = @projekt_phase.mitmachbox_survey_id
    removed = mitmachbox_client.suspicious_responses.remove(survey_id)["removed"].to_i
    Mitmachbox::ResultsCache.expire(survey_id)

    redirect_to results_tab_path, notice: t("#{I18N_SCOPE}.removed", count: removed, n: removed)
  rescue Mitmachbox::Error => e
    redirect_to results_tab_path, alert: mitmachbox_write_failed_text(t("#{I18N_SCOPE}.failed"), e)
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
end
