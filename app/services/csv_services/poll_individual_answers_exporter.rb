module CsvServices
  class PollIndividualAnswersExporter < CsvServices::BaseService
    require "csv"

    def initialize(poll, address_grouping: nil)
      @poll = poll
      @address_grouping = address_grouping
    end

    def call
      CSV.generate(headers: true, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << headers

        answers.each do |answer|
          csv << row(answer)
        end
      end
    end

    private

      def headers
        [
          "Teilnehmer",
          *(sanitize_for_csv(address_grouping_label) if @address_grouping),
          "Frage",
          *("Zeile" if matrix?),
          "Antwort",
          "Offene Antwort",
          "Gewicht",
          "Abgegeben am"
        ]
      end

      def row(answer)
        [
          respondent_token(answer.author_id),
          *(sanitize_for_csv(address_grouping_values[answer.author_id]) if @address_grouping),
          sanitize_for_csv(strip_tags(question_title(answer.question))),
          *(sanitize_for_csv(strip_tags(answer.row&.title)) if matrix?),
          sanitize_for_csv(strip_tags(answer_text(answer))),
          sanitize_for_csv(strip_tags(answer.open_answer_text)),
          answer.answer_weight,
          answer.created_at&.strftime("%d.%m.%Y %H:%M")
        ]
      end

      def matrix?
        return @matrix if defined?(@matrix)

        @matrix = Poll::Question.where(poll_id: @poll.id).joins(:votation_type)
          .merge(VotationType.matrix).exists?
      end

      def answer_text(answer)
        return answer.answer unless answer.map_points?

        answer.map_points.sort_by(&:id).map { |point| "#{point.latitude}, #{point.longitude}" }.join("; ")
      end

      def answers
        @answers ||= Poll::Answer
          .where(question_id: @poll.question_ids)
          .includes(:map_points, { row: :translations },
                    question: [:context, :votation_type, { parent_question: :context }])
          .order(:author_id, :question_id, :id)
      end

      # Maps each author to a stable, sequential pseudonym (R001, R002, ...) so
      # answers from the same person stay linkable without exposing any personal
      # data. Ordered by author_id, so the mapping is deterministic for a given
      # set of respondents.
      def respondent_token(author_id)
        tokens[author_id]
      end

      def tokens
        @tokens ||= begin
          author_ids = answers.map(&:author_id).uniq
          width = [author_ids.size.to_s.length, 3].max

          author_ids.each_with_index.each_with_object({}) do |(author_id, index), map|
            map[author_id] = "R#{(index + 1).to_s.rjust(width, "0")}"
          end
        end
      end

      def address_grouping_label
        @address_grouping.name.presence || @address_grouping.key
      end

      # The value the registered address of each author has in the chosen
      # grouping (e.g. a zone). Authors without a registered address are not
      # in the map and get an empty cell.
      def address_grouping_values
        @address_grouping_values ||= begin
          address_ids = User.unscoped.where(id: tokens.keys).where.not(registered_address_id: nil)
            .pluck(:id, :registered_address_id).to_h
          groupings = RegisteredAddress.where(id: address_ids.values.uniq).pluck(:id, :groupings).to_h

          address_ids.transform_values { |address_id| groupings[address_id].to_h[@address_grouping.key] }
        end
      end

      def question_title(question)
        question.context_title.present? ? "#{question.title} (#{question.context_title})" : question.title
      end
  end
end
