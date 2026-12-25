# Every text of a template that can be changed, by an id that says where it
# stands: "survey.q5.title", "timeline.3.text", "block.2.7". The texts still
# carry their marks.
class ProjektTemplate::Texts
  def initialize(template:, removed_phases: [])
    @template = template
    @removed_phases = removed_phases
  end

  def [](id)
    all[id]
  end

  def all
    @all ||= [projekt_texts, *phase_texts, *block_texts].reduce(:merge)
  end

  # The part an id belongs to: "projekt", the key of a phase or "block.3".
  def self.section_of(id)
    id.start_with?("block.") ? id.split(".").first(2).join(".") : id.split(".").first
  end

  private

    attr_reader :template, :removed_phases

    def projekt_texts
      { "projekt.name" => template.projekt["name"], "projekt.subtitle" => template.projekt["subtitle"] }
    end

    def phase_texts
      template.phases.reject { |phase| removed_phases.include?(phase["key"]) }.map do |phase|
        key = phase["key"]

        { "#{key}.name" => phase["name"] }
          .merge(survey_texts(key, phase["survey"]))
          .merge(numbered(phase["milestones"], "#{key}.", %w[title text]))
          .merge(numbered(phase["events"], "#{key}.", %w[title text location]))
          .merge(numbered(phase.dig("budget", "stages"), "#{key}.", %w[name summary]))
          .merge(field_texts(key, phase["fields"]))
      end
    end

    def survey_texts(key, survey)
      return {} if survey.blank?

      texts = { "#{key}.title" => survey["name"], "#{key}.summary" => survey["summary"] }
      questions = survey["sections"].flat_map { |section| section["questions"] }

      texts
        .merge(numbered(survey["sections"], "#{key}.s", %w[title text duration]))
        .merge(numbered(questions, "#{key}.q", %w[title hint]))
        .merge(*questions.each.with_index(1).map do |question, number|
 choice_texts("#{key}.q#{number}", question) end)
    end

    def choice_texts(id, question)
      items = numbered(question["items"], "#{id}.i", %w[title hint])
      answers = question["answers"].to_a.each.with_index(1).to_h do |answer, number|
        ["#{id}.a#{number}", answer["title"]]
      end

      items.merge(answers)
    end

    def field_texts(key, fields)
      fields.to_a.each.with_index(1).reduce(numbered(fields, "#{key}.f",
%w[name hint])) do |texts, (field, number)|
        id = "#{key}.f#{number}"
        choices = field["choices"].to_a.each.with_index(1).to_h do |choice, index|
 ["#{id}.c#{index}", choice] end
        confirmation = field["confirmation"].to_h.transform_keys { |name| "#{id}.confirmation_#{name}" }

        texts.merge(choices).merge(confirmation)
      end
    end

    def numbered(entries, prefix, names)
      entries.to_a.each.with_index(1).with_object({}) do |(entry, number), texts|
        names.each do |name|
          texts["#{prefix}#{number}.#{name}"] = joined(entry[name]) if entry[name].present?
        end
      end
    end

    # A text can be a list whose entries depend on a phase.
    def joined(text)
      return text if !text.is_a?(Array)

      text.reject { |part| removed_phases.include?(part["phase"]) }.pluck("text").join(" ")
    end

    def block_texts
      template.numbered_content_blocks.map { |block| block.texts(removed_phases: removed_phases) }
    end
end
