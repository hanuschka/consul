# The language a citizen answers the online form in. The platform keeps the
# texts per language (prompt_i18n / label_i18n) and marks each one current,
# stale or missing; only a current text is ever shown, anything else is the
# German original, exactly as on the box.
class Mitmachbox::FormLanguage
  GERMAN = "de".freeze

  # The requested language when the survey has it (German always counts),
  # else the Consul language when the survey has it, else German. A stale link
  # or a removed language therefore never raises.
  def self.resolve(requested:, locale:, languages:)
    offered = [GERMAN, *Array(languages).map(&:to_s)]

    [requested, locale].each do |candidate|
      code = candidate.to_s
      return code if offered.include?(code)
    end

    GERMAN
  end

  EASY_LANGUAGE = "ls".freeze

  # The text of a question (prompt) or an option (label) in the language.
  def self.text(item, lang)
    translation(item, lang) || item["prompt"] || item["label"]
  end

  # The lang attribute for the text shown in the language: the language of a
  # translation, German for Leichte Sprache, nil for German and for a German
  # fallback (WCAG 3.1.2).
  def self.lang_attribute(item, lang)
    html_lang(lang) if translation(item, lang)
  end

  # The HTML language code of a survey language: Leichte Sprache is German.
  def self.html_lang(lang)
    lang.to_s == EASY_LANGUAGE ? GERMAN : lang.to_s
  end

  # The current, non-blank translation of a question or option, else nil.
  def self.translation(item, lang)
    return if lang.to_s == GERMAN

    translations = item["prompt_i18n"] || item["label_i18n"]
    entry = translations.is_a?(Hash) ? translations[lang.to_s] : nil
    return unless entry.is_a?(Hash) && entry["state"] == "current"

    entry["text"].presence
  end

  # The box's screen text (ui_texts[lang][key], e.g. progress, next, last,
  # required) for the form in a language other than German, its %d turned
  # into the form's {current} and {total}; nil where the form keeps its own.
  def self.ui_text(ui_texts, lang, key)
    return if lang.to_s == GERMAN || !ui_texts.is_a?(Hash)

    text = ui_texts.dig(lang.to_s, key.to_s)
    return if text.blank?

    placeholders = %w[{current} {total}].each
    text.gsub("%d") { placeholders.next }
  end

  # The platform shows "Maschinell übersetzt" for every language but German
  # and Leichte Sprache (showsMachineNote in languages.ts).
  def self.machine_note?(lang)
    ![GERMAN, EASY_LANGUAGE].include?(lang.to_s)
  end
end
