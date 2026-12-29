# The only writer of a template draft: the form and the tools of the chat both
# go through it. Every change is checked against the template, so what is stored
# can always be built into a projekt, and all of them can be taken back.
class ProjektTemplates::DraftEditor
  class EditError < StandardError; end

  MAX_TEXT_LENGTH = 5000
  MAX_PLACEHOLDER_LENGTH = 200
  # Poll::Question asks for at least this many.
  MIN_QUESTION_LENGTH = 4
  MIN_ANSWERS = 2
  QUESTION_TITLE = /\.q\d+(?:\.i\d+)?\.title\z/
  TIME = /\A(?:[01]\d|2[0-3]):[0-5]\d\z/

  attr_reader :projekt_import

  # Without a journal the change is not part of a conversation.
  def initialize(projekt_import:, journal: nil)
    @projekt_import = projekt_import
    @journal = journal
  end

  def draft
    projekt_import.template_draft
  end

  # `texts` holds the new wording by id, with the values the marks stand for
  # already filled in, the way it was read.
  def update_texts(texts)
    edit("update_template_texts", count: texts.size) do |draft, state|
      raise EditError, "No texts given." if texts.empty?

      changed = texts.to_h { |id, text| [id, stored_text(draft, id, text)] }
      merged = state["texts"].merge(changed)

      state.merge("texts" => merged.reject { |id, text| draft.template_texts[id] == text })
    end
  end

  # Values of nil are left as they are, an empty one empties the placeholder.
  def update_details(starts_on: nil, ends_on: nil, placeholders: {})
    fields = [("period" if starts_on || ends_on), *placeholders.keys].compact

    edit("update_template_details", fields: fields) do |draft, state|
      raise EditError, "Nothing to change was given." if fields.empty?

      period = checked_period(starts_on || draft.starts_on.iso8601, ends_on || draft.ends_on.iso8601)

      state.merge(
        "starts_on" => period.begin.iso8601,
        "ends_on" => period.end.iso8601,
        "placeholders" => checked_placeholders(draft, state["placeholders"], placeholders),
        "dates" => state["dates"].select { |_id, dates| dates_within?(dates, period) }
      )
    end
  end

  # A phase has a start and an end, an event a day and a time, a milestone and a
  # stage of a budget a day.
  def update_dates(id, start_date: nil, end_date: nil, start_time: nil)
    edit("update_template_dates", id: id) do |draft, state|
      dates = dates_for(draft, id, start_date, end_date, start_time)

      state.merge("dates" => state["dates"].merge(id => (state["dates"][id] || {}).merge(dates)))
    end
  end

  def remove(ids)
    edit("remove_template_parts", ids: ids) do |draft, state|
      check_part_ids(draft, ids)
      phases, questions = split_parts(draft, ids)
      updated = state.merge(
        "removed_phases" => state["removed_phases"] | phases,
        "removed_questions" => state["removed_questions"] | questions
      )
      check_enough_left(draft.template, updated)

      updated
    end
  end

  def restore(ids)
    edit("restore_template_parts", ids: ids) do |draft, state|
      check_part_ids(draft, ids)

      state.merge(
        "removed_phases" => state["removed_phases"] - ids,
        "removed_questions" => state["removed_questions"] - ids
      )
    end
  end

  private

    attr_reader :journal

    # The lock reads the import again, so two changes at the same time, one from
    # the form and one from the chat, do not undo each other.
    def edit(action, details)
      projekt_import.with_lock do
        raise EditError, "The projekt is being created right now." if projekt_import.submitting?

        current = draft
        projekt_import.update!(source_overlay: yield(current, current.state))
        journal&.record(action, details.merge(labels: labels(details[:ids] || [details[:id]].compact)))
      end

      draft
    end

    # Worded when the change is made: the names may change again later.
    def labels(ids)
      ids.map { |id| draft.label(id) }
    end

    def stored_text(draft, id, text)
      original = draft.template_texts[id]
      raise EditError, "There is no text with the id #{id}." if original.blank?

      text = text.to_s.squish
      raise EditError, "The text #{id} must not be empty." if text.blank?
      raise EditError, "The text #{id} is too long (#{MAX_TEXT_LENGTH} characters at most)." if
        text.length > MAX_TEXT_LENGTH
      raise EditError, "The question #{id} is too short." if
        id.match?(QUESTION_TITLE) && text.length < MIN_QUESTION_LENGTH

      draft.marks.restore(text, original: "#{draft.raw_text(id)} #{original}")
    end

    def checked_period(starts_on, ends_on)
      period = parse_date(starts_on)..parse_date(ends_on)
      raise EditError, "The end has to be after the start." if period.end <= period.begin

      period
    end

    def checked_placeholders(draft, current, changes)
      unknown = changes.keys - draft.template.placeholder_names
      raise EditError, "Unknown placeholders: #{unknown.join(", ")}." if unknown.any?

      values = with_readable_amounts(
        draft.template, changes.compact.transform_values { |value| value.to_s.squish }
      )
      required = draft.template.fields.select(&:required).map(&:placeholder)
      values.each do |name, value|
        raise EditError, "#{name} must not be empty." if value.blank? && required.include?(name)
        raise EditError, "The value for #{name} is too long." if value.length > MAX_PLACEHOLDER_LENGTH
        raise EditError, "The value for #{name} must not contain brackets." if value.match?(/[\[\]{}]/)
      end

      current.merge(values).compact_blank
    end

    def with_readable_amounts(template, values)
      amounts = template.fields.select(&:amount).map(&:placeholder)

      values.to_h do |name, value|
        next [name, value] if value.blank? || amounts.exclude?(name)
        raise EditError, "#{name} has to be a whole number such as 50.000." if
          ProjektTemplate::Amount.parse(value).nil?

        [name, ProjektTemplate::Amount.normalize(value)]
      end
    end

    def dates_within?(dates, period)
      dates.slice("start_date", "end_date").values.all? { |date| period.cover?(Date.iso8601(date)) }
    end

    def dates_for(draft, id, start_date, end_date, start_time)
      key, number = id.to_s.split(".", 2)
      phase = draft.phases.find { |candidate| candidate["key"] == key }

      if phase && number.nil? && phase["starts_on"].present?
        phase_dates(draft, key, start_date, end_date)
      elsif phase && phase["budget"].present? && phase["budget"]["stages"][number.to_i - 1] &&
            number.to_i.positive?
        stage_dates(draft, key, number.to_i, start_date)
      elsif phase && phase["events"].to_a[number.to_i - 1] && number.to_i.positive?
        event_dates(draft, start_date, start_time)
      elsif phase && phase["milestones"].to_a[number.to_i - 1] && number.to_i.positive?
        raise EditError, "A milestone needs a start_date." if start_date.blank?

        { "start_date" => parse_date(start_date).iso8601 }
      else
        raise EditError, "#{id} has no dates of its own."
      end
    end

    def phase_dates(draft, key, start_date, end_date)
      current = draft.schedule.phase_period(key)
      first_day = start_date.present? ? parse_date(start_date) : current.begin
      last_day = end_date.present? ? parse_date(end_date) : current.end
      raise EditError, "The phase would end before it starts." if last_day < first_day

      check_within_projekt(draft, first_day, last_day)

      { "start_date" => first_day.iso8601, "end_date" => last_day.iso8601 }
    end

    # A stage ends when the next one begins, so its start is all there is to set.
    def stage_dates(draft, key, number, start_date)
      raise EditError, "A stage needs a start_date. It ends when the next stage starts." if start_date.blank?
      raise EditError, "The first stage starts with its phase. Change the dates of #{key} instead." if
        number == 1

      day = parse_date(start_date)
      earliest = draft.schedule.stage_period(key, number - 1).begin + 1
      latest = draft.schedule.stage_period(key, number).end
      raise EditError, "Stage #{number} has to start between #{earliest.iso8601} and #{latest.iso8601}. " \
                       "Move the neighbouring stage or the phase first." if !day.between?(earliest, latest)

      { "start_date" => day.iso8601 }
    end

    def event_dates(draft, start_date, start_time)
      raise EditError, "Give a start_date or a start_time." if start_date.blank? && start_time.blank?
      raise EditError, "start_time has to look like 18:30." if start_time.present? && !start_time.match?(TIME)

      day = parse_date(start_date) if start_date.present?
      check_within_projekt(draft, day) if day

      { "start_date" => day&.iso8601, "start_time" => start_time.presence }.compact
    end

    def check_within_projekt(draft, *dates)
      return if dates.all? { |date| date.between?(draft.starts_on, draft.ends_on) }

      raise EditError, "The projekt runs from #{draft.starts_on.iso8601} to #{draft.ends_on.iso8601}. " \
                       "Change its period first or choose dates inside it."
    end

    def split_parts(draft, ids)
      ids.partition { |id| draft.template.phase(id) }
    end

    def check_part_ids(draft, ids)
      questions = draft.template.questions
      unknown = ids - draft.template.phases.pluck("key") - questions.keys - questions.values.flatten
      raise EditError, "Nothing given." if ids.empty?
      raise EditError, "These parts do not exist: #{unknown.join(", ")}." if unknown.any?
    end

    def check_enough_left(template, state)
      removed = state["removed_questions"]
      raise EditError, "At least one phase has to stay." if
        (template.phases.pluck("key") - state["removed_phases"]).empty?

      template.questions.group_by { |id, _parts| id.split(".").first }.each do |phase_key, questions|
        next if questions.any? { |id, _parts| removed.exclude?(id) }

        raise EditError, "This would remove every question. Remove the phase #{phase_key} instead."
      end

      template.questions.each do |id, parts|
        minimum = parts.first.to_s.start_with?("#{id}.a") ? MIN_ANSWERS : 1
        next if parts.empty? || (parts - removed).size >= minimum

        raise EditError, "Too little of #{id} would be left. Remove the whole question instead."
      end
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      raise EditError, "#{value} is not a date. Use YYYY-MM-DD."
    end
end
