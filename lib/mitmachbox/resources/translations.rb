class Mitmachbox::Resources::Translations < Mitmachbox::Resources::Base
  LANGUAGE_FORMAT = /\A[a-z]{2}\z/

  # Stores or confirms the translation of one question or, with option_id, of
  # one option. Send text: to replace the text, confirm: true to mark the
  # current text as up to date.
  def update(survey_id, version_id, question_id:, lang:, text: nil, confirm: false, option_id: nil)
    path = "/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/questions/#{segment(question_id)}"
    path += "/options/#{segment(option_id)}" unless option_id.nil?
    path += "/translations/#{language(lang)}"

    body = confirm ? { confirm: true } : { text: text }
    client.patch(path, body: body)
  end

  # Stores many texts of one language in one call. texts maps "q:<id>" /
  # "o:<id>" to the text. Answers { "stored", "errors", "version" }.
  def bulk_update(survey_id, version_id, lang, texts)
    client.put(
      "/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/translations/#{language(lang)}",
      body: { texts: texts }
    )
  end

  private

    def language(value)
      raise ArgumentError, "Invalid language: #{value.inspect}" unless LANGUAGE_FORMAT.match?(value.to_s)

      value.to_s
    end
end
