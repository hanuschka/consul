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

  # The text of a question (prompt) or an option (label) in the language.
  def self.text(item, lang)
    german = item["prompt"] || item["label"]
    return german if lang.to_s == GERMAN

    translations = item["prompt_i18n"] || item["label_i18n"]
    entry = translations.is_a?(Hash) ? translations[lang.to_s] : nil
    return german unless entry.is_a?(Hash) && entry["state"] == "current"

    entry["text"].presence || german
  end

  # The platform shows "Maschinell übersetzt" for every language but German
  # and Leichte Sprache (showsMachineNote in languages.ts).
  def self.machine_note?(lang)
    ![GERMAN, "ls"].include?(lang.to_s)
  end
end
