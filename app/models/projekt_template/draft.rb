# The projekt an admin is preparing from a template: the template itself, the
# answers of the form and every change made since. Nothing of it is a projekt
# yet; it lives on the import until the admin confirms.
class ProjektTemplate::Draft
  STATE_DEFAULTS = {
    "placeholders" => {},
    "removed_phases" => [],
    "removed_questions" => [],
    "texts" => {},
    "dates" => {}
  }.freeze

  PhaseSummary = Struct.new(:key, :type, :name, :period, :question_count, :stages, keyword_init: true)
  StageSummary = Struct.new(:id, :name, :period, keyword_init: true)

  attr_reader :template, :state

  def initialize(template:, state:)
    @template = template
    @state = STATE_DEFAULTS.merge(state)
  end

  def starts_on
    Date.iso8601(state["starts_on"])
  end

  def ends_on
    Date.iso8601(state["ends_on"])
  end

  def placeholders
    state["placeholders"]
  end

  def removed_phases
    state["removed_phases"]
  end

  # Questions ("survey.q5") and single statements or answers of one
  # ("survey.q9.i3", "survey.q1.a3").
  def removed_questions
    state["removed_questions"]
  end

  def removed?(id)
    removed_phases.include?(id) || removed_questions.include?(id)
  end

  def phases
    template.phases.reject { |phase| removed_phases.include?(phase["key"]) }
  end

  def schedule
    @schedule ||= ProjektTemplate::Schedule.new(
      template: template,
      starts_on: starts_on,
      ends_on: ends_on,
      removed_phases: removed_phases,
      overrides: state["dates"]
    )
  end

  def marks
    @marks ||= ProjektTemplate::Marks.new(schedule: schedule, placeholders: placeholders)
  end

  def template_texts
    @template_texts ||= ProjektTemplate::Texts.new(template: template, removed_phases: removed_phases)
  end

  # Nil for a text the template does not have.
  def text(id)
    raw = raw_text(id)
    raw && marks.fill(raw)
  end

  def raw_text(id)
    return if template_texts[id].nil?

    state["texts"][id] || template_texts[id]
  end

  def name
    text("projekt.name")
  end

  # What an admin reads instead of an id, also for a part that was left out.
  def label(id)
    texts = ProjektTemplate::Texts.new(template: template)
    text_id = ["#{id}.name", "#{id}.title", id].find { |candidate| texts[candidate] }

    text_id ? marks.fill(state["texts"][text_id] || texts[text_id]) : id
  end

  # The day of the first event stands in for the period of a phase that has none.
  def phase_summaries
    phases.map do |phase|
      key = phase["key"]
      event_date = schedule.event_date(key, 1) if phase["events"].present?

      PhaseSummary.new(
        key: key,
        type: phase["type"],
        name: text("#{key}.name"),
        period: schedule.phase_period(key) || (event_date && (event_date..event_date)),
        question_count: (question_ids(key).size if phase["survey"].present?),
        stages: stage_summaries(phase)
      )
    end
  end

  # The questions of a survey that are still part of it.
  def question_ids(phase_key)
    template.questions.keys.select { |id| id.start_with?("#{phase_key}.") } - removed_questions
  end

  def too_short_notice
    names = schedule.too_short_phases.map do |key|
      I18n.t(
        "adm.projekts.templates.too_short",
        phase: text("#{key}.name"),
        days: template.phase(key)["minimum_days"]
      )
    end

    names.join(" ").presence
  end

  def bundle
    @bundle ||= ProjektTemplates::BuildBundle.call(draft: self)
  end

  # The placeholders nobody has filled in yet, in the order they appear.
  def open_placeholders
    @open_placeholders ||= visible_texts(bundle.slice("projekt", "page", "phases", "content_blocks"))
      .flat_map { |text| text.scan(ProjektTemplate::Marks::PLACEHOLDER) }
      .map { |mark| mark[1..-2] }
      .uniq
  end

  private

    def stage_summaries(phase)
      key = phase["key"]

      phase.dig("budget", "stages").to_a.each_index.map do |index|
        id = "#{key}.#{index + 1}"
        StageSummary.new(id: id, name: text("#{id}.name"), period: schedule.stage_period(key, index + 1))
      end
    end

    def visible_texts(value)
      case value
      when Hash then value.values.flat_map { |entry| visible_texts(entry) }
      when Array then value.flat_map { |entry| visible_texts(entry) }
      when String then [value.include?("[") ? Nokogiri::HTML5.fragment(value).text : ""]
      else []
      end
    end
end
