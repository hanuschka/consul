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

  # Mirrors MAX_BULK_TEXTS on the platform, which refuses a larger call.
  MAX_BULK_TEXTS = 200

  # Stores many texts of one language. texts maps "q:<id>" / "o:<id>" to
  # the text. Sends them in calls of at most MAX_BULK_TEXTS and answers
  # { "stored", "errors", "version" } for all of them, with the version
  # as the last call left it.
  def bulk_update(survey_id, version_id, lang, texts)
    path = "/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/translations/#{language(lang)}"
    answers = texts.each_slice(MAX_BULK_TEXTS).map { |slice| client.put(path, body: { texts: slice.to_h }) }
    return client.put(path, body: { texts: texts }) if answers.empty?

    { "stored" => answers.flat_map { |answer| Array(answer["stored"]) },
      "errors" => answers.reduce({}) { |errors, answer| errors.merge(Hash(answer["errors"])) },
      "version" => answers.last["version"] }
  end

  private

    def language(value)
      raise ArgumentError, "Invalid language: #{value.inspect}" unless LANGUAGE_FORMAT.match?(value.to_s)

      value.to_s
    end
end
