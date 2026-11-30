# The visible free texts of a Mitmachbox phase's open questions, read live from
# the platform and scrubbed (CON-3434). Nothing is stored: the caller (the AI
# run) passes the result to Mitmachbox::OpenAnswerThemes and lets it go.
#
#   Mitmachbox::OpenAnswerTexts.new(projekt_phase, stats).call
#   # => [{ question_id: 11, prompt: "Was fehlt?", total: 41,
#   #       texts: [{ local: 1, text: "Mehr Bänke [entfernt]", changed: true }] }]
#
# Per question with open_answer_count > 0: the platform's newest-first list
# (hidden, i.e. moderated texts are never requested: no include_hidden), page
# by page until MAX_PER_QUESTION texts, a short page (fewer than PAGE_SIZE
# items) or an empty page; a missing `total` stops nothing. `total` is the
# platform's count of visible texts (the number of texts read when it names
# none), `local` a run-local number from 1,
# never the platform's id. Without a configured platform or a created survey
# the result is empty and the platform is not called.
#
# Free texts are citizen input: nothing here logs, caches or rescues. A
# platform error (Mitmachbox::Error) goes to the caller.
class Mitmachbox::OpenAnswerTexts
  MAX_PER_QUESTION = 300
  PAGE_SIZE = 50

  def initialize(projekt_phase, stats)
    @projekt_phase = projekt_phase
    @stats = stats
  end

  def call
    return [] unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    client = Mitmachbox::Client.new
    questions.map { |question| question_texts(client, question) }
  end

  private

    # The questions with open answers, string keys.
    def questions
      results = @stats.to_h.deep_stringify_keys["results"]
      list = results.is_a?(Hash) ? Array(results["questions"]) : []
      list.select { |question| question.is_a?(Hash) && question["open_answer_count"].to_i.positive? }
    end

    def question_texts(client, question)
      raw, total = fetch(client, question["id"])
      texts = raw.each_with_index.map do |text, index|
        scrubbed = Mitmachbox::OpenAnswerScrubber.scrub(text)
        { local: index + 1, text: scrubbed.text, changed: scrubbed.changed? }
      end

      { question_id: question["id"], prompt: question["prompt"].to_s, total: total, texts: texts }
    end

    # [texts, total]: the platform's order is kept, the list cut at the cap.
    def fetch(client, question_id)
      texts = []
      total = nil
      page = 1

      loop do
        response = client.open_answers.list(@projekt_phase.mitmachbox_survey_id, question_id: question_id, page: page)
        items = Array(response.is_a?(Hash) ? response["items"] : nil)
        total = response["total"].to_i if response.is_a?(Hash) && response["total"].present?
        texts.concat(items.filter_map { |item| item["text"].to_s if item.is_a?(Hash) && item["text"].present? })

        break if items.empty? || texts.size >= MAX_PER_QUESTION || items.size < PAGE_SIZE

        page += 1
      end

      [texts.first(MAX_PER_QUESTION), total || texts.size]
    end
end
