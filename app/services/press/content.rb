# The numbers and texts behind the project's „Presse & Veröffentlichung“ tab.
#
# Prefilled from the stored project evaluation (ProjektEvaluation, read only,
# never recomputed) and, for the selected Mitmachbox phases, from the
# platform's approved key figures; what the admin saved (ProjektPressSetting)
# wins. The platform read is optional: when it fails, the other figures stay.
class Press::Content
  class EmptySelection < StandardError; end

  SCOPE = "adm.projekts.projekts.press.prefill".freeze
  MAX_FIGURES = ProjektPressSetting::MAX_FIGURES

  def initialize(projekt, acting_user: nil)
    @projekt = projekt
    @acting_user = acting_user
  end

  # Active phases of a supported type that have a phase evaluation in the
  # completed project evaluation, in phase order.
  def selectable_phases
    evaluable.map(&:first)
  end

  # The stored selection (nil: every evaluable phase); a phase deactivated or
  # deleted since drops out silently.
  def selected_phases
    ids = setting.phase_ids
    return selectable_phases if ids.nil?

    selectable_phases.select { |phase| ids.include?(phase.id) }
  end

  def saved?
    setting.saved_content?
  end

  def evaluation_ready?
    selectable_phases.any?
  end

  def values
    return skeleton.merge(setting.content) if saved?
    return skeleton unless evaluation_ready?

    skeleton.merge(
      "headline" => I18n.t("#{SCOPE}.headline"),
      "dank" => dank,
      "kennzahlen" => figure_options.first(MAX_FIGURES).map { |option| option.slice("value", "label") }
    )
  end

  # Every figure the selected phases offer, in phase order: the phase's own
  # key figure, then (Mitmachbox) the platform's approved ones.
  def figure_options
    @figure_options ||= selected_phases.flat_map do |phase|
      figures = [phase_figure(phase)].compact + platform_figures(phase)
      figures.map { |figure| figure.merge("phase_title" => phase.title) }
    end
  end

  def participants_total
    totals = evaluation&.data.to_h["totals"]
    totals.is_a?(Hash) ? totals["total_participants"].to_i : 0
  end

  def period
    phases = selected_phases
    starts = phases.filter_map(&:start_date)
    ends = phases.filter_map(&:end_date)
    return if starts.empty? || ends.empty?

    [starts.min, ends.max]
  end

  # Raises ActiveRecord::RecordInvalid (German messages) for a text over its
  # limit or more than four figures; nothing is stored then.
  def save!(content_hash)
    setting.content = content_hash
    setting.save!
    reset_figures
    self
  end

  # Ids outside selectable_phases are dropped; nothing left is refused.
  def select_phases!(ids)
    wanted = Array(ids).map(&:to_i)
    chosen = selectable_phases.map(&:id) & wanted
    raise EmptySelection, "no selectable phase in #{wanted.inspect}" if chosen.empty?

    setting.update!(phase_ids: chosen)
    reset_figures
    self
  end

  private

    def setting
      @setting ||= ProjektPressSetting.for(@projekt)
    end

    def evaluation
      return @evaluation if defined?(@evaluation)

      @evaluation = @projekt.projekt_evaluation
    end

    def skeleton
      { "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => "" }
    end

    def dank
      total = participants_total
      return "" unless total.positive?

      I18n.t("#{SCOPE}.dank", count: total, number: ActiveSupport::NumberHelper.number_to_delimited(total))
    end

    # [[ProjektPhase, ProjektPhaseEvaluation]] ordered by given_order.
    def evaluable
      @evaluable ||= load_evaluable
    end

    def load_evaluable
      return [] unless evaluation&.completed?

      rows = evaluation.projekt_phase_evaluations.includes(:projekt_phase)
                       .where("data->>'phase_type' IS NOT NULL").to_a
      pairs = rows.filter_map do |row|
        phase = row.projekt_phase
        [phase, row] if evaluable_phase?(phase)
      end

      pairs.sort_by { |phase, _row| [phase.given_order || Float::INFINITY, phase.id] }
    end

    def evaluable_phase?(phase)
      phase.present? && phase.active? && phase.projekt_id == @projekt.id &&
        ProjektEvaluations::AggregateStatistics::PHASE_COLLECTORS.key?(phase.type)
    end

    def row_for(phase)
      evaluable.find { |candidate, _row| candidate.id == phase.id }&.last
    end

    def phase_figure(phase)
      config = ProjektEvaluations::AggregateStatistics::PHASE_KPI_CONFIG[phase.type]
      stats = row_for(phase)&.data.to_h["stats"]
      count = stats.is_a?(Hash) && config ? stats[config[:kpi_key]] : nil
      return unless count.is_a?(Numeric)

      figure(count.to_i, I18n.t(config[:kpi_label_key]))
    end

    # The approved key figures of the phase's survey. Only read for a Mitmachbox
    # phase with a survey; any platform failure leaves them out.
    def platform_figures(phase)
      return [] unless phase.is_a?(ProjektPhase::MitmachboxPhase) && phase.remote_survey_created?
      return [] unless Mitmachbox.configured?

      report = platform_client.reports.find(phase.mitmachbox_survey_id)
      insights = report.is_a?(Hash) ? report["insights"] : nil
      return [] unless insights.is_a?(Hash) && insights["status"] == "approved"

      content = insights["content"].is_a?(Hash) ? insights["content"] : {}
      Array(content["headline"]).filter_map do |entry|
        next unless entry.is_a?(Hash)

        figure(entry["value"], entry["label"])
      end
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Press] Reading key figures for phase ##{phase.id} failed: #{e.class}")
      []
    end

    def platform_client
      @platform_client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end

    def figure(value, label)
      value = ProjektPressSetting.clean_text(value).first(ProjektPressSetting::LIMITS["value"])
      label = ProjektPressSetting.clean_text(label).first(ProjektPressSetting::LIMITS["label"])
      return if value.empty? && label.empty?

      { "value" => value, "label" => label }
    end

    def reset_figures
      @figure_options = nil
    end
end
