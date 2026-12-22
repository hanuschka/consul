# Cross tabs in the evaluation of a Mitmachbox phase: the preview of one pair
# (a question and a feature) and the pinning of tables on the platform, which
# keeps the list and computes the tables.
#
# Included by PhasesController. Both actions need the phase's update right and
# a survey on the platform, like the other Mitmachbox write actions. The
# preview stores nothing. Pinning and unpinning send one pair and the intent;
# the list that goes to the platform is the one the platform reports right
# before, with the pair added or removed, so two admins do not overwrite each
# other from stale forms. Then the stored statistics of the phase are
# refreshed, so the footer and the PDF show the new tables.
module Adm::Projekts::MitmachboxCrosstabActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  CROSSTAB_SCOPE = "adm.projekts.projekts.evaluation.mitmachbox.crosstabs".freeze
  # Lineage keys are short.
  CROSSTAB_KEY_LENGTH = 200

  def mitmachbox_crosstab
    authorize_phase(:update?)
    return redirect_to(mitmachbox_overview_adm_projekts_phase_path(@projekt_phase)) unless crosstab_survey_ready?

    @return_to = crosstab_return_to
    question = crosstab_key(params[:question])
    by = crosstab_key(params[:by])

    if question && by
      @pair = { question: question, by: by }
      client = mitmachbox_client
      table = client.reports.crosstab(@projekt_phase.mitmachbox_survey_id, question: question, by: by)
      @table = table.is_a?(Hash) ? table : {}
      load_crosstab_report(client)
      @pinned = crosstab_pairs_of(@crosstab_report)
      @max_pinned = @crosstab_max_pinned
    else
      @crosstab_error = t("#{CROSSTAB_SCOPE}.invalid")
    end
  # Answered with status 200 and rendered inside the frame, so the frame shows
  # the sentence of the failure: a redirect would end as "Content missing".
  rescue Mitmachbox::Error => e
    @crosstab_error = e.api_code == "invalid_crosstab" ? t("#{CROSSTAB_SCOPE}.invalid") : mitmachbox_error_message(e)
  end

  def mitmachbox_crosstab_pins
    authorize_phase(:update?)
    return redirect_to(mitmachbox_overview_adm_projekts_phase_path(@projekt_phase)) unless crosstab_survey_ready?

    question = crosstab_key(params[:question])
    by = crosstab_key(params[:by])
    return head(:bad_request) unless question && by

    pair = { question: question, by: by }
    unpin = params[:unpin].present?
    client = mitmachbox_client
    load_crosstab_report(client)
    current = crosstab_pairs_of(@crosstab_report)
    pairs = unpin ? current - [pair] : (current | [pair])

    client.reports.pin_crosstabs(@projekt_phase.mitmachbox_survey_id, pairs)
    refresh_stored_crosstab_stats

    redirect_to crosstab_return_to, notice: t("#{CROSSTAB_SCOPE}.#{unpin ? 'unpinned' : 'pinned'}")
  rescue Mitmachbox::Error => e
    Rails.logger.warn("[Evaluation] Pinning cross tabs for phase ##{@projekt_phase.id} failed: #{e.class}")
    redirect_to crosstab_return_to, alert: crosstab_pin_error_text(e)
  end

  private

    def crosstab_survey_ready?
      Mitmachbox.configured? && @projekt_phase.is_a?(ProjektPhase::MitmachboxPhase) &&
        @projekt_phase.remote_survey_created?
    end

    # Only the two pages that show the picker. An exact comparison with the
    # paths built from the phase, never a prefix or host check: anything else
    # (another page, another host, a path with a query) falls back to the tab.
    def crosstab_return_to
      allowed = [
        evaluation_adm_projekts_phase_path(@projekt_phase),
        evaluation_phase_adm_projekts_projekt_path(@projekt_phase.projekt, phase_id: @projekt_phase.id)
      ]

      allowed.include?(params[:return_to]) ? params[:return_to] : allowed.first
    end

    def crosstab_key(value)
      value.is_a?(String) && value.present? && value.length <= CROSSTAB_KEY_LENGTH ? value : nil
    end

    # The report as the platform has it now: the pinned list, the limit and
    # the tables it can compute. Without a hash there is no list to change, so
    # the action stops as a platform failure (a PUT would replace the list).
    def load_crosstab_report(client)
      report = client.reports.find(@projekt_phase.mitmachbox_survey_id)
      raise Mitmachbox::Error unless report.is_a?(Hash)

      settings = report["settings"].is_a?(Hash) ? report["settings"] : {}
      @crosstab_report = report
      @crosstab_max_pinned = settings["max_pinned"].to_i
    end

    # [{ question:, by: }] of the tables the platform computes now. A pinned
    # pair whose question is gone has no table and is left out: the platform
    # refuses a list with such a pair.
    def crosstab_pairs_of(report)
      helpers.mitmachbox_crosstab_pairs(report)
    end

    def stored_phase_evaluation_row
      @projekt_phase.projekt.projekt_evaluation
        &.projekt_phase_evaluations
        &.find_by(projekt_phase_id: @projekt_phase.id)
    end

    # The stored copy carries the pinned tables of the footer and the PDF. A
    # row that is being generated is left alone. A failure here must not take
    # the flash away: only the class of the error is logged.
    def refresh_stored_crosstab_stats
      row = stored_phase_evaluation_row
      return if row.nil? || row.processing?

      ProjektEvaluations::GeneratePhaseEvaluation.refresh_regular_stats(row)
    rescue StandardError => e
      Rails.logger.warn("[Evaluation] Refresh after pinning cross tabs for phase ##{@projekt_phase.id} failed: #{e.class}")
    end

    # The two refusals of the platform have their own sentence; the free
    # message of a validation is English, so every other failure gets the
    # general text of the error. The limit is the one the platform reported
    # before the PUT; without it the general text is used.
    def crosstab_pin_error_text(error)
      case error.api_code
      when "invalid_crosstab"
        t("#{CROSSTAB_SCOPE}.invalid")
      when "too_many_pinned_crosstabs"
        if @crosstab_max_pinned.to_i.positive?
          t("#{CROSSTAB_SCOPE}.too_many", max: @crosstab_max_pinned)
        else
          mitmachbox_error_message(error)
        end
      else
        mitmachbox_error_message(error)
      end
    end
end
