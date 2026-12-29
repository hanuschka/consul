# Fills the marks of a template text -- {{survey.end}} from the schedule,
# [Gemeinde] from what the admin entered -- and puts them back into a text that
# was edited after it had been filled in. Without the way back, an edited
# sentence would keep the old date once the period of the projekt changes.
class ProjektTemplate::Marks
  VALUE_MARK = /\{\{[a-z_]+(?:\.[a-z0-9_]+)+\}\}/
  PLACEHOLDER = /\[[^\[\]\n]{2,80}\]/
  ANY = Regexp.union(VALUE_MARK, PLACEHOLDER)

  def initialize(schedule:, placeholders:)
    @schedule = schedule
    @placeholders = placeholders
  end

  # One pass, so a value that looks like a mark is not filled in again. A mark
  # without a value stays as it is.
  def fill(text)
    text.gsub(ANY) { |mark| value_of(mark) || mark }
  end

  # `original` is the text the edited one was made from, marks included.
  def restore(text, original:)
    marks_by_value = marks_by_value(original)
    return text if marks_by_value.empty?

    longest_first = marks_by_value.keys.sort_by { |value| -value.length }
    values = Regexp.union(longest_first)

    text.gsub(/(?<![[:alnum:]])(?:#{values})(?![[:alnum:]])/) { |value| marks_by_value[value] }
  end

  private

    attr_reader :schedule, :placeholders

    # What the text itself uses comes first: two marks can share a value, such
    # as two phases that end on the same day.
    def marks_by_value(original)
      marks = original.scan(ANY) + placeholders.keys.map { |name| "[#{name}]" }

      marks.uniq.each_with_object({}) do |mark, result|
        value = value_of(mark)
        result[value] ||= mark if value.present?
      end
    end

    def value_of(mark)
      return schedule.value(mark[2..-3]) if mark.start_with?("{{")

      placeholders[mark[1..-2]].presence
    end
end
