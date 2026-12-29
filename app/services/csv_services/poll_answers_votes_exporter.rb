module CsvServices
  class PollAnswersVotesExporter < CsvServices::BaseService
    require "csv"

    def initialize(poll)
      @poll = poll
    end

    def call
      root_questions = @poll.questions.root_questions.where(contextualize_by_poll_question_id: nil).order(given_order: :asc, id: :asc).to_a
      question_ids = root_questions.flat_map { |question| [question.id, *question.nested_questions.map(&:id)] }
      @vote_totals = ::Polls::AnswerVoteTotals.call(question_ids)
      @respondents = Poll::Answer.where(question_id: question_ids).group(:question_id).distinct.count(:author_id)
      @row_respondents = Poll::Answer.where(question_id: question_ids).where.not(row_id: nil)
        .group(:row_id).distinct.count(:author_id)
      @voters_count = @poll.voters.count

      CSV.generate(headers: false, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << ["Teilnehmende insgesamt", @voters_count]
        csv << []

        root_questions.each do |root_question|
          if root_question.matrix_question?
            process_matrix(root_question, csv)
            next
          end

          csv << question_headers(root_question)

          root_question.question_answers.each do |question_answer|
            csv << row(question_answer)
          end

          process_open_answers(root_question, csv)

          csv << []

          root_question.nested_questions.map do |nested_question|
            if nested_question.matrix_question?
              process_matrix(nested_question, csv)
              next
            end

            csv << question_headers(nested_question)

            nested_question.question_answers.each do |question_answer|
              csv << row(question_answer)
            end

            process_open_answers(nested_question, csv)

            csv << []
          end
        end
      end
    end

    private

      def question_headers(question)
        headers = []
        headers.push("#{question_title(question)} (Antwortende: #{@respondents.fetch(question.id, 0)})")

        if question.question_answers.any?
          headers.push("Stimmenanzahl")
          headers.push("%")
          if weighted?(question)
            headers.push("Stimmabgaben")
            (1..max_answer_weight(question)).each { |weight| headers.push("Gewicht #{weight}") }
          end
        end

        headers
      end

      def row(question_answer)
        question = question_answer.question
        row = []
        row.push question_answer.title
        votes = @vote_totals.votes_for(question_answer)
        row.push votes
        row.push number_to_percentage(
                   participants_percentage(votes),
                   precision: 1,
                   strip_insignificant_zeros: true,
                   separator: ",",
                   format: "%n%"
                 )

        if weighted?(question)
          row.push question_answer.total_voters
          distribution = question_answer.weight_distribution
          (1..max_answer_weight(question)).each { |weight| row.push(distribution[weight] || 0) }
        end

        row
      end

      def process_matrix(question, csv)
        question.rows.each do |matrix_row|
          csv << ["#{question_title(question)}: #{matrix_row.title} " \
                  "(Antwortende: #{@row_respondents.fetch(matrix_row.id, 0)})", "Stimmenanzahl", "%"]

          question.question_answers.each do |question_answer|
            votes = @vote_totals.votes_for(question_answer, row: matrix_row)
            csv << [question_answer.title, votes, formatted_percentage(votes)]
          end

          csv << []
        end
      end

      def formatted_percentage(votes)
        number_to_percentage(participants_percentage(votes), precision: 1, strip_insignificant_zeros: true,
                                                             separator: ",", format: "%n%")
      end

      def participants_percentage(votes)
        return 0 if @voters_count.zero?

        (votes.to_f / @voters_count * 100).round(1)
      end

      def weighted?(question)
        question.votation_type&.multiple_with_weight?
      end

      def max_answer_weight(question)
        @max_answer_weight ||= {}
        @max_answer_weight[question.id] ||= begin
          votation_type = question.votation_type
          configured = votation_type&.max_votes_per_answer || votation_type&.max_votes
          observed = Poll::Answer.where(question_id: question.id).maximum(:answer_weight)
          [configured, observed, 1].compact.max
        end
      end

      def process_open_answers(question, csv)
        open_answer = question.open_question_answer
        return if open_answer.blank? || open_answer.all_open_answers.blank?

        open_answer.all_open_answers.each do |user_open_answer|
          csv << [sanitize_for_csv(user_open_answer.open_answer_text), "offene Antwort"]
        end
      end

      def question_title(question)
        question.context.present? ? "#{question.title} (#{question.context.title})" : question.title
      end
  end
end
