# The numbers and texts behind the project's „Presse & Veröffentlichung“ tab.
#
# Prefilled from the stored project evaluation (ProjektEvaluation, read only,
# never recomputed) and, for the selected Mitmachbox phases, from the
# platform's approved key figures; what the admin saved (ProjektPressSetting)
# wins. The platform read is optional: when it fails, the other figures stay,
# and once the platform is unreachable no further phase is asked in the same
# instance (each attempt would wait out the client's timeouts).
#
# Reads (values, selected_phases, ...) always see the persisted setting. A
# failed save! keeps what was typed apart in #rejected_content, for the form
# that is rendered again (#form_values), and leaves the persisted state alone.
class Press::Content
  class EmptySelection < StandardError; end

  SCOPE = "adm.projekts.projekts.press.prefill".freeze
  MAX_FIGURES = ProjektPressSetting::MAX_FIGURES
  TEXT_KINDS = %w[press_release amtsblatt social_post].freeze
  # The key in a phase's stored stats (written by the collectors of
  # ProjektEvaluations::AggregateStatistics) that counts who took part in it.
  PARTICIPANT_KEYS = {
    "ProjektPhase::ProposalPhase" => "unique_participants",
    "ProjektPhase::BudgetPhase" => "unique_participants",
    "ProjektPhase::VotingPhase" => "participants_count",
    "ProjektPhase::CommentPhase" => "unique_commenters",
    "ProjektPhase::MitmachboxPhase" => "responses_total"
  }.freeze
  # Phase types whose own key figures add up over several phases to one figure
  # (things counted, never people: two votings may share their voters).
  SUMMED_TYPES = PARTICIPANT_KEYS.keys - ["ProjektPhase::VotingPhase"]

  # The normalised content of the last save! that was refused, nil otherwise.
  attr_reader :rejected_content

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
      "kennzahlen" => suggested_figures.first(MAX_FIGURES).map { |option| option.slice("value", "label") }
    )
  end

  # Every figure the selected phases offer: first the sums of the phase types
  # that more than one selected phase shares (SUMMED_TYPES, titled „alle
  # Phasen“), then in phase order the phase's own key figure and (Mitmachbox)
  # the platform's approved ones.
  def figure_options
    @figure_options ||= total_figures + selected_phases.flat_map do |phase|
      phase_figures(phase).map { |figure| figure.merge("phase_title" => phase.title) }
    end
  end

  # The Dank the evaluation suggests now, when the saved Dank names a number
  # and none of its numbers is the current participant count; nil otherwise.
  def dank_update
    return unless saved? && evaluation_ready?

    suggestion = dank
    numbers = values["dank"].to_s.scan(/\d[\d.]*/).map { |number| number.delete(".").to_i }
    return if suggestion.blank? || numbers.empty? || numbers.include?(participants_total)

    suggestion
  end

  # The figures one phase offers: its own key figure, then (Mitmachbox) the
  # platform's approved ones. [{ "value", "label" }]. Read once per phase;
  # platform: false leaves the platform out (only what Consul stores).
  def phase_figures(phase, platform: true)
    own = [phase_figure(phase)].compact
    return own unless platform

    @phase_figures ||= {}
    @phase_figures[phase.id] ||= own + platform_figures(phase)
  end

  # True when the form shows the evaluation's suggestion: nothing saved, no
  # refused save! to show again, and at least one selected phase to draw on.
  def prefilled?
    !saved? && rejected_content.nil? && selected_phases.any?
  end

  # What the content form shows: the values of a refused save! (so nothing the
  # admin typed is lost); the blank skeleton while nothing is saved and no
  # phase is selected (nothing to prefill from); otherwise the same as #values.
  def form_values
    return skeleton.merge(rejected_content) if rejected_content
    return skeleton if !saved? && selected_phases.empty?

    values
  end

  # The drafted or edited text of a kind (TEXT_KINDS), nil when there is none.
  # Reads the persisted setting; a text that is blank counts as none.
  def text(kind)
    texts = setting.texts
    entry = texts.is_a?(Hash) ? texts[kind.to_s] : nil
    value = entry.is_a?(Hash) ? entry["text"] : nil

    value.to_s.strip.presence if value.is_a?(String)
  end

  # The stored entry of a drafted text (status, run_id, text, ...), nil when
  # there is none.
  def text_entry(kind)
    texts = setting.texts
    entry = texts.is_a?(Hash) ? texts[kind.to_s] : nil

    entry if entry.is_a?(Hash)
  end

  # "running", "done" or "failed", nil without an entry. A run that has been
  # running for longer than a job may (its worker died) counts as failed, so
  # the tab never waits for ever.
  def text_status(kind)
    entry = text_entry(kind)
    status = entry && entry["status"].to_s.presence
    return status unless status == "running" && text_run_stale?(entry)

    "failed"
  end

  # Marks the kind as running for the run_id; an earlier text stays, so a
  # failed run loses nothing. A run that is already going (and not stale) is
  # left alone, checked under the row's lock, so a double click starts one job:
  # false then, true when the run was started.
  def start_text!(kind, run_id)
    update_text(kind) do |entry|
      next if entry["status"] == "running" && !text_run_stale?(entry)

      entry.merge("status" => "running", "run_id" => run_id, "started_at" => Time.current.iso8601)
    end
  end

  # Stores the result of a run. Only while that run is still the stored one
  # (an edit or a newer run took its place otherwise); true when written.
  def finish_text!(kind, run_id, result)
    update_text(kind, run_id: run_id) do |_entry|
      done = { "status" => "done", "text" => result["text"], "generated_at" => result["generated_at"],
               "edited_at" => nil, "model" => result["model"], "unverified" => Array(result["unverified"]),
               "phase_ids" => Array(result["phase_ids"] || selected_phases.map(&:id)) }
      # the facts the text was checked against, for the recheck of an edit
      result["facts"].is_a?(Hash) ? done.merge("facts" => result["facts"]) : done
    end
  end

  # The run failed: status failed, the earlier text stays. Only for the stored run.
  def fail_text!(kind, run_id)
    update_text(kind, run_id: run_id) { |entry| entry.except("run_id", "started_at").merge("status" => "failed") }
  end

  # The admin's own version of a text (also over a failed or running run,
  # which it ends). edited_at marks it; unverified is the recheck's result.
  def save_text!(kind, text, unverified:)
    update_text(kind) do |entry|
      entry.except("run_id", "started_at").merge(
        "status" => "done", "text" => text.to_s, "edited_at" => Time.current.iso8601,
        "unverified" => Array(unverified)
      )
    end
  end

  # The sum of the selected phases' own participant counts (PARTICIPANT_KEYS),
  # from their stored phase evaluation.
  def participants_total
    participant_counts.sum
  end

  # True when more than one selected phase counts participants: the total is
  # then a sum of participations (one person may have joined several phases),
  # not a number of people.
  def participations?
    participant_counts.count(&:positive?) > 1
  end

  def period
    phases = selected_phases
    starts = phases.filter_map(&:start_date)
    ends = phases.filter_map(&:end_date)
    return if starts.empty? || ends.empty?

    [starts.min, ends.max]
  end

  # Raises ActiveRecord::RecordInvalid (German messages) for a text over its
  # limit or more than four figures; nothing is stored then, the persisted
  # state stays as it was and the typed values are in #rejected_content.
  def save!(content_hash)
    persist do |record|
      record.content = content_hash
      @rejected_content = record.content
      record.save!
    end
    @rejected_content = nil
    self
  end

  # Ids outside selectable_phases are dropped; nothing left is refused.
  def select_phases!(ids)
    wanted = Array(ids).map(&:to_i)
    chosen = selectable_phases.map(&:id) & wanted
    raise EmptySelection, "no selectable phase in #{wanted.inspect}" if chosen.empty?

    persist { |record| record.update!(phase_ids: chosen) }
    self
  end

  private

    def setting
      @setting ||= ProjektPressSetting.for(@projekt)
    end

    # Writes on a fresh copy of the stored row, so a refused or raced write
    # never leaves anything on the setting the reads use. Two requests that
    # both find no row (double submit, autosave) both insert; the loser meets
    # the unique index (or its validation) and retries once on the winner's row.
    def persist
      attempts = 0
      begin
        record = ProjektPressSetting.for(@projekt)
        yield record
        @setting = record
        reset_figures
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
        attempts += 1
        raise if attempts > 1 || !lost_race?(e, record)

        retry
      end
    end

    # Changes one kind's entry under the row's lock, so two kinds finishing at
    # once never overwrite each other. The block gets the current entry ({}
    # when none) and returns the new one. With run_id the write happens only
    # while the stored run is that one. Returns whether it wrote.
    def update_text(kind, run_id: nil)
      attempts = 0
      begin
        record = ProjektPressSetting.for(@projekt)
        record.save! if record.new_record?
        wrote = false
        record.with_lock do
          texts = record.texts.is_a?(Hash) ? record.texts.deep_dup : {}
          entry = texts[kind.to_s].is_a?(Hash) ? texts[kind.to_s] : {}
          next if run_id && (entry["status"] != "running" || entry["run_id"] != run_id)

          changed = yield(entry)
          next if changed.nil?

          texts[kind.to_s] = changed
          record.update_columns(texts: texts, updated_at: Time.current)
          wrote = true
        end
        @setting = record.reload
        wrote
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
        attempts += 1
        raise if attempts > 1 || !lost_race?(e, record)

        retry
      end
    end

    def text_run_stale?(entry)
      started = Time.zone.parse(entry["started_at"].to_s)
      started.present? && started < (Ai::Settings::JOB_MAX_RUN_TIME + 5.minutes).ago
    rescue ArgumentError
      false
    end

    def lost_race?(error, record)
      return true if error.is_a?(ActiveRecord::RecordNotUnique)

      record.new_record? && record.errors.of_kind?(:projekt_id, :taken)
    end

    def evaluation
      return @evaluation if defined?(@evaluation)

      @evaluation = @projekt.projekt_evaluation
    end

    def skeleton
      { "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => "" }
    end

    # The suggestion of the form: a sum stands in for the own figures it adds up.
    def suggested_figures
      summed = summed_phase_ids
      total_figures + selected_phases.flat_map do |phase|
        figures = phase_figures(phase)
        summed.include?(phase.id) && phase_figure(phase) ? figures.drop(1) : figures
      end
    end

    # One figure per SUMMED_TYPES type that more than one selected phase with
    # an own figure shares: the sum of their counts.
    def total_figures
      @total_figures ||= summed_groups.map do |type, counts|
        total = counts.values.sum
        figure(total, figure_label(type, total)).merge("phase_title" => I18n.t("#{SCOPE}.all_phases"))
      end
    end

    def summed_phase_ids
      summed_groups.values.flat_map(&:keys)
    end

    # { type => { phase id => own count } } for the types that are summed.
    def summed_groups
      @summed_groups ||= selected_phases.select { |phase| SUMMED_TYPES.include?(phase.type) }
                                        .group_by(&:type)
                                        .transform_values { |phases| own_counts(phases) }
                                        .select { |_type, counts| counts.size > 1 }
    end

    def own_counts(phases)
      phases.to_h { |phase| [phase.id, own_count(phase)] }.compact
    end

    def dank
      total = participants_total
      return "" unless total.positive?

      key = participations? ? "dank_participations" : "dank"
      I18n.t("#{SCOPE}.#{key}", count: total, number: ActiveSupport::NumberHelper.number_to_delimited(total))
    end

    def participant_counts
      @participant_counts ||= selected_phases.map do |phase|
        stats = row_for(phase)&.data.to_h["stats"]
        key = PARTICIPANT_KEYS[phase.type]
        (stats.is_a?(Hash) && key ? integer_value(stats[key]) : nil) || 0
      end
    end

    # [[ProjektPhase, ProjektPhaseEvaluation]] ordered by given_order.
    def evaluable
      @evaluable ||= load_evaluable
    end

    # A regeneration (pending, processing) or a failed one keeps the phase rows
    # of the last completed run, so the tab stays usable meanwhile: it needs an
    # evaluation that was completed at least once.
    def load_evaluable
      return [] unless evaluation && (evaluation.completed? || evaluation.generated_at.present?)

      rows = evaluation.projekt_phase_evaluations.includes(projekt_phase: :translations)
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
      count = own_count(phase)
      return unless count

      figure(count, figure_label(phase.type, count))
    end

    # The count of the phase's own key figure in its stored stats, nil without one.
    def own_count(phase)
      config = ProjektEvaluations::AggregateStatistics::PHASE_KPI_CONFIG[phase.type]
      stats = row_for(phase)&.data.to_h["stats"]
      stats.is_a?(Hash) && config ? integer_value(stats[config[:kpi_key]]) : nil
    end

    # The label of a phase type's own key figure, in the singular for a 1.
    def figure_label(type, count)
      key = ProjektEvaluations::AggregateStatistics::PHASE_KPI_CONFIG.fetch(type)[:kpi_label_key]
      I18n.t("#{SCOPE}.figures.#{key.split('.').last}", count: count, default: I18n.t(key))
    end

    # The approved key figures of the phase's survey. Only read for a Mitmachbox
    # phase with a survey; any platform failure leaves them out.
    def platform_figures(phase)
      return [] unless phase.is_a?(ProjektPhase::MitmachboxPhase) && phase.remote_survey_created?
      return [] unless Mitmachbox.configured?
      return [] if @platform_unreachable

      report = platform_client.reports.find(phase.mitmachbox_survey_id)
      insights = report.is_a?(Hash) ? report["insights"] : nil
      return [] unless insights.is_a?(Hash) && insights["status"] == "approved"

      content = insights["content"].is_a?(Hash) ? insights["content"] : {}
      Array(content["headline"]).filter_map do |entry|
        next unless entry.is_a?(Hash)

        figure(entry["value"], entry["label"])
      end
    rescue Mitmachbox::ConnectionError => e
      @platform_unreachable = true
      Rails.logger.warn("[Press] Platform unreachable reading key figures for phase ##{phase.id}: #{e.class}")
      []
    rescue Mitmachbox::Error, JSON::ParserError => e
      # JSON::ParserError: a 200 whose body is no JSON, treated as a refusal
      Rails.logger.warn("[Press] Reading key figures for phase ##{phase.id} failed: #{e.class}")
      []
    end

    def platform_client
      @platform_client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end

    # A count from stored data: a number or a string of digits, nothing else.
    def integer_value(value)
      case value
      when Numeric then value.to_i
      when String then value.strip.match?(/\A\d+\z/) ? value.strip.to_i : nil
      end
    end

    def figure(value, label)
      value = ProjektPressSetting.clean_text(value).first(ProjektPressSetting::LIMITS["value"])
      label = ProjektPressSetting.clean_text(label).first(ProjektPressSetting::LIMITS["label"])
      return if value.empty? && label.empty?

      { "value" => value, "label" => label }
    end

    def reset_figures
      @figure_options = nil
      @phase_figures = nil
      @participant_counts = nil
      @total_figures = nil
      @summed_groups = nil
    end
end
