# A complete projekt that ships with the application and can be picked when a
# projekt is created. It lives in config/projekt_templates/<key>: template.yml
# with the phases and everything inside them, content_blocks/ with the texts of
# the projekt page. The comment on top of a template.yml explains its marks.
class ProjektTemplate
  DIRECTORY = Rails.root.join("config", "projekt_templates")

  # One question of the form that is filled in before the projekt is created.
  Field = Struct.new(:placeholder, :label, :hint, :required, :amount, keyword_init: true)

  attr_reader :key, :definition, :content_blocks

  def self.all
    @all ||= DIRECTORY.glob("*/template.yml").sort.map { |path| load_from(path.dirname) }.sort_by(&:title)
  end

  def self.find(key)
    all.find { |template| template.key == key.to_s }
  end

  def self.load_from(directory)
    definition = YAML.safe_load_file(directory.join("template.yml"))
    content_blocks = definition["content_blocks"].index_with do |name|
      directory.join("content_blocks", "#{name}.html").read
    end

    new(key: directory.basename.to_s, definition: definition, content_blocks: content_blocks)
  end

  # A draft keeps the template it was started from: a deploy in the middle of a
  # conversation must not change the projekt the admin has already gone through.
  def self.from_snapshot(snapshot)
    new(
      key: snapshot["key"],
      definition: snapshot["definition"],
      content_blocks: snapshot["content_blocks"]
    )
  end

  def initialize(key:, definition:, content_blocks:)
    @key = key
    @definition = definition
    @content_blocks = content_blocks
  end

  def snapshot
    { "key" => key, "definition" => definition, "content_blocks" => content_blocks }
  end

  def title
    definition["title"]
  end

  def description
    definition["description"]
  end

  def icon
    definition["icon"].presence || "dashboard_customize"
  end

  def locale
    definition["locale"]
  end

  def guidance
    definition["guidance"].to_s
  end

  def projekt
    definition["projekt"]
  end

  def phases
    definition["phases"]
  end

  def phase(key)
    phases.find { |phase| phase["key"] == key.to_s }
  end

  # Stands in for the id of the phase until the projekt exists.
  def phase_id(key)
    phases.index { |phase| phase["key"] == key.to_s } + 1
  end

  # In the order they stand on the projekt page.
  def numbered_content_blocks
    @numbered_content_blocks ||= definition["content_blocks"].map.with_index(1) do |name, number|
      ProjektTemplate::ContentBlock.new(number: number, html: content_blocks.fetch(name))
    end
  end

  # The questions of all surveys by id, each with the ids of the answers or
  # statements it consists of.
  def questions
    @questions ||= phases.each_with_object({}) do |phase, result|
      questions = phase.dig("survey", "sections").to_a.flat_map { |section| section["questions"] }

      questions.each.with_index(1) do |question, number|
        id = "#{phase["key"]}.q#{number}"
        kind, parts = question["items"].present? ? ["i", question["items"]] : ["a", question["answers"].to_a]
        result[id] = (1..parts.size).map { |position| "#{id}.#{kind}#{position}" }
      end
    end
  end

  # Every placeholder that occurs in the texts, with or without a form field.
  def placeholder_names
    @placeholder_names ||= ProjektTemplate::Texts.new(template: self).all.values
      .flat_map { |text| text.scan(ProjektTemplate::Marks::PLACEHOLDER) }
      .map { |mark| mark[1..-2] }
      .uniq
  end

  def fields
    definition["fields"].map do |field|
      Field.new(
        placeholder: field["placeholder"],
        label: field["label"],
        hint: field["hint"],
        required: field["required"].present?,
        amount: field["amount"].present?
      )
    end
  end

  def reference_period
    @reference_period ||= Date.iso8601(definition["reference_period"]["starts_on"])..
                          Date.iso8601(definition["reference_period"]["ends_on"])
  end
end
