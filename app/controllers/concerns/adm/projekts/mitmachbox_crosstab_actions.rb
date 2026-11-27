# Cross tabs in the evaluation of a Mitmachbox phase: the preview of one pair
# (a question and a feature) and the pinning of tables on the platform, which
# keeps the list and computes the tables.
#
# Included by PhasesController. Both actions need the phase's update right and
# a survey on the platform, like the other Mitmachbox write actions. The
# preview stores nothing. Pinning replaces the whole list with the pairs the
# form sends, then refreshes the stored statistics of the phase, so the
# footer and the PDF show the new tables.
module Adm::Projekts::MitmachboxCrosstabActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  CROSSTAB_SCOPE = "adm.projekts.projekts.evaluation.mitmachbox.crosstabs".freeze
  # Lineage keys are short; the platform limits the list far below this.
  CROSSTAB_MAX_PAIRS = 100
  CROSSTAB_KEY_LENGTH = 200

  def mitmachbox_crosstab
    authorize_phase(:update?)
    return redirect_to(mitmachbox_overview_adm_projekts_phase_path(@projekt_phase)) unless crosstab_survey_ready?

    @return_to = crosstab_return_to
    @pins = crosstab_pairs_param || []
    question = crosstab_key(params[:question])
    by = crosstab_key(params[:by])

    if question && by
      @pair = { question: question, by: by }
      table = mitmachbox_client.reports.crosstab(@projekt_phase.mitmachbox_survey_id, question: question, by: by)
      @table = table.is_a?(Hash) ? table : {}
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

    pairs = crosstab_pairs_param
    return head(:bad_request) if pairs.nil?

    mitmachbox_client.reports.pin_crosstabs(@projekt_phase.mitmachbox_survey_id, pairs)
    refresh_stored_crosstab_stats

    redirect_to crosstab_return_to, notice: t("#{CROSSTAB_SCOPE}.#{params[:unpin].present? ? 'unpinned' : 'pinned'}")
  rescue Mitmachbox::Error => e
    redirect_to crosstab_return_to, alert: crosstab_pin_error_text(e, pairs)
  end

  private

    def crosstab_survey_ready?
      Mitmachbox.configured? && @projekt_phase.remote_survey_created?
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

    # [{ question:, by: }] from pins[][question], pins[][by], without
    # duplicates; [] without the parameter, nil when it is malformed.
    def crosstab_pairs_param
      raw = params[:pins]
      return [] if raw.blank?

      entries = if raw.is_a?(Array)
        raw
      elsif raw.respond_to?(:values)
        raw.values
      else
        [raw]
      end
      return nil if entries.size > CROSSTAB_MAX_PAIRS

      pairs = entries.map do |entry|
        return nil unless entry.is_a?(ActionController::Parameters)

        question = crosstab_key(entry[:question])
        by = crosstab_key(entry[:by])
        return nil unless question && by

        { question: question, by: by }
      end

      pairs.uniq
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

    # The platform's limit comes from the stored report; without it, the
    # list was one pair over the limit.
    def crosstab_max_pinned(pairs)
      stored = stored_phase_evaluation_row&.data&.dig("stats", "report", "max_pinned").to_i

      stored.positive? ? stored : [pairs.to_a.size - 1, 1].max
    end

    # The two refusals of the platform have their own sentence; the free
    # message of a validation is English, so every other failure gets the
    # general text of the error.
    def crosstab_pin_error_text(error, pairs)
      case error.api_code
      when "invalid_crosstab"
        t("#{CROSSTAB_SCOPE}.invalid")
      when "too_many_pinned_crosstabs"
        t("#{CROSSTAB_SCOPE}.too_many", max: crosstab_max_pinned(pairs))
      else
        mitmachbox_error_message(error)
      end
    end
end
