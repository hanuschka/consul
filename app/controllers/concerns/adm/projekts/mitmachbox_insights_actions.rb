# The key figures („Kernaussagen“) of a Mitmachbox phase: up to four figures,
# each a value and a label, that sum up the phase's result. They live on the
# platform as the survey's key figures (insights.headline); once released
# they make the result board in the Tafel tab available.
#
# Included by PhasesController. The card sits in the phase's evaluation tab
# and is read live from the platform; saving needs the phase's update right.
# No AI: the admin writes the figures, prefilled from the stored evaluation.
module Adm::Projekts::MitmachboxInsightsActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  INSIGHTS_SCOPE = "adm.projekts.phases.mitmachbox_insights".freeze
  # The platform keeps four figures; the result board cuts longer texts
  # (ResultTafel::LIMITS), so Consul keeps them within these lengths.
  INSIGHTS_MAX_FIGURES = 4
  INSIGHTS_LIMITS = { "value" => 10, "label" => 70 }.freeze
  INSIGHTS_COMMANDS = %w[save approve withdraw].freeze

  def mitmachbox_insights
    authorize_phase(:update?)
    return redirect_to(evaluation_adm_projekts_phase_path(@projekt_phase)) unless insights_survey_ready?

    figures = insights_figures_from_params
    if figures.empty?
      return redirect_to(evaluation_adm_projekts_phase_path(@projekt_phase), alert: t("#{INSIGHTS_SCOPE}.empty"))
    end

    approve = insights_command == "approve"
    mitmachbox_client.reports.update_insights(@projekt_phase.mitmachbox_survey_id, headline: figures, approve: approve)

    redirect_to evaluation_adm_projekts_phase_path(@projekt_phase),
                notice: t("#{INSIGHTS_SCOPE}.#{approve ? 'approved' : 'saved'}")
  rescue Mitmachbox::Error => e
    Rails.logger.warn("[Mitmachbox] Saving key figures for phase ##{@projekt_phase.id} failed: #{e.class}")
    redirect_to evaluation_adm_projekts_phase_path(@projekt_phase), alert: mitmachbox_error_message(e)
  end

  private

    def insights_survey_ready?
      Mitmachbox.configured? && @projekt_phase.is_a?(ProjektPhase::MitmachboxPhase) &&
        @projekt_phase.remote_survey_created?
    end

    # For the evaluation tab: sets @mitmachbox_insights (the card's data) when
    # the phase has a survey and the user may update it, or
    # @mitmachbox_insights_unreachable when the platform does not answer.
    def load_mitmachbox_insights
      return unless insights_survey_ready?
      return unless Adm::Projekts::ProjektPhasePolicy.new(current_user, @projekt_phase).update?

      report = mitmachbox_client.reports.find(@projekt_phase.mitmachbox_survey_id)
      @mitmachbox_insights = insights_card_data(report.is_a?(Hash) ? report["insights"] : nil)
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] Reading key figures for phase ##{@projekt_phase.id} failed: #{e.class}")
      @mitmachbox_insights_unreachable = true
    end

    # { status:, approved_on:, figures: [{ "value", "label", "unverified" }],
    #   suggested: } with exactly INSIGHTS_MAX_FIGURES rows (blanks at the end).
    def insights_card_data(insights)
      insights = insights.is_a?(Hash) ? insights : {}
      content = insights["content"].is_a?(Hash) ? insights["content"] : {}
      status = %w[draft approved].include?(insights["status"]) ? insights["status"] : "none"
      unverified = Array(content["unverified"]).select { |path| path.is_a?(String) }

      figures = Array(content["headline"]).select { |figure| figure.is_a?(Hash) }
                                          .first(INSIGHTS_MAX_FIGURES).each_with_index.map do |figure, index|
        { "value" => insights_text(figure["value"]), "label" => insights_text(figure["label"]),
          "unverified" => unverified.any? { |path| path.start_with?("headline.#{index}.") } }
      end

      suggested = status == "none" && figures.empty?
      figures = insights_suggestions if suggested

      { status: status, approved_on: insights_date(insights["approved_at"]), suggested: suggested && figures.any?,
        figures: figures + Array.new(INSIGHTS_MAX_FIGURES - figures.size) { { "value" => "", "label" => "" } } }
    end

    # Taken from the phase's stored evaluation: answers, places (when there
    # are any) and days with answers.
    def insights_suggestions
      stats = @phase_row&.data.to_h["stats"]
      stats = stats.is_a?(Hash) ? stats : {}

      suggestions = [["responses_total", "responses"], ["places_count", "places"], ["days_count", "days"]]
      suggestions.filter_map do |key, label|
        count = stats[key]
        next unless count.is_a?(Numeric) && count.positive?

        { "value" => insights_text(count.to_i.to_s), "label" => t("#{INSIGHTS_SCOPE}.suggestions.#{label}") }
      end
    end

    def insights_figures_from_params
      insights = params[:insights]
      rows = insights.is_a?(ActionController::Parameters) ? insights[:figures] : nil
      rows = rows.values if rows.is_a?(ActionController::Parameters)
      return [] unless rows.is_a?(Array)

      rows.filter_map do |row|
        next unless row.is_a?(ActionController::Parameters) || row.is_a?(Hash)

        value = insights_text(row[:value] || row["value"], INSIGHTS_LIMITS["value"])
        label = insights_text(row[:label] || row["label"], INSIGHTS_LIMITS["label"])
        { "value" => value, "label" => label } unless value.empty? && label.empty?
      end.first(INSIGHTS_MAX_FIGURES)
    end

    def insights_command
      INSIGHTS_COMMANDS.include?(params[:commit_action]) ? params[:commit_action] : "save"
    end

    def insights_text(value, limit = nil)
      text = value.is_a?(String) || value.is_a?(Numeric) ? value.to_s.strip : ""
      limit ? text.first(limit) : text
    end

    def insights_date(value)
      return nil unless value.is_a?(String)

      Time.iso8601(value).in_time_zone(Mitmachbox::TIME_ZONE).to_date
    rescue ArgumentError
      nil
    end
end
