# What the project's „Presse & Veröffentlichung“ tab keeps: which evaluated
# phases feed it (phase_ids, nil = every evaluable phase), the editable press
# content and the drafted texts.
#
# content: { "headline", "dank", "naechste_schritte" => String,
#            "kennzahlen" => [{ "value", "label" }] }, only the keys that were
# saved. The limits are the platform's (the graphics cut nothing, they refuse
# a text that does not fit).
class ProjektPressSetting < ApplicationRecord
  LIMITS = {
    "headline" => 40,
    "dank" => 80,
    "value" => 10,
    "label" => 70,
    "naechste_schritte" => 240
  }.freeze
  MAX_FIGURES = 4
  TEXT_KEYS = %w[headline dank naechste_schritte].freeze
  FIGURES_KEY = "kennzahlen".freeze
  FIELD_SCOPE = "adm.projekts.projekts.press.content.fields".freeze

  belongs_to :projekt

  validates :projekt_id, uniqueness: true
  validate :content_within_limits
  validate :phase_ids_not_empty

  before_validation :normalize_attributes

  def self.for(projekt)
    find_or_initialize_by(projekt_id: projekt.id)
  end

  def self.normalize_content(raw)
    raw = raw.to_unsafe_h if raw.respond_to?(:to_unsafe_h)
    return {} unless raw.is_a?(Hash)

    raw = raw.stringify_keys
    normalized = {}
    TEXT_KEYS.each { |key| normalized[key] = clean_text(raw[key]) if raw.key?(key) }
    normalized[FIGURES_KEY] = normalize_figures(raw[FIGURES_KEY]) if raw.key?(FIGURES_KEY)
    normalized
  end

  def self.normalize_figures(raw)
    raw = raw.to_unsafe_h if raw.respond_to?(:to_unsafe_h)
    raw = raw.values if raw.is_a?(Hash)
    return [] unless raw.is_a?(Array)

    raw.filter_map do |row|
      row = row.to_unsafe_h if row.respond_to?(:to_unsafe_h)
      next unless row.is_a?(Hash)

      row = row.stringify_keys
      figure = { "value" => clean_text(row["value"]), "label" => clean_text(row["label"]) }
      figure unless figure.values.all?(&:empty?)
    end
  end

  def self.clean_text(value)
    value.is_a?(String) || value.is_a?(Numeric) ? value.to_s.strip : ""
  end

  def content=(value)
    super(self.class.normalize_content(value))
  end

  def phase_ids=(value)
    super(value.nil? ? nil : Array(value).map(&:to_i).uniq)
  end

  def saved_content?
    content.present?
  end

  def figures
    content[FIGURES_KEY] || []
  end

  private

    def normalize_attributes
      self.content = content
      self.texts = {} unless texts.is_a?(Hash)
    end

    # nil means every evaluable phase; an empty list would mean none.
    def phase_ids_not_empty
      errors.add(:phase_ids, :blank) if phase_ids == []
    end

    def content_within_limits
      TEXT_KEYS.each do |key|
        next if content[key].to_s.size <= LIMITS.fetch(key)

        errors.add(:base, :field_too_long, field: field_label(key), count: LIMITS.fetch(key))
      end

      if figures.size > MAX_FIGURES
        errors.add(:base, :too_many_figures, count: MAX_FIGURES)
        return
      end

      figures.each_with_index do |figure, index|
        %w[value label].each do |key|
          next if figure[key].to_s.size <= LIMITS.fetch(key)

          errors.add(:base, :figure_field_too_long,
                     position: index + 1, field: field_label(key), count: LIMITS.fetch(key))
        end
      end
    end

    def field_label(key)
      I18n.t("#{FIELD_SCOPE}.#{key}")
    end
end
