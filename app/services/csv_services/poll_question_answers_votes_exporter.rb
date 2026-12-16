module CsvServices
  class PollQuestionAnswersVotesExporter < CsvServices::BaseService
    require "csv"

    Cell = Struct.new(:question_label, :answer_label, :column_label, :total, :votes, :question_votes,
                      keyword_init: true)

    def initialize(question)
      @question = question
      @poll = question.poll
      @other_poll_questions = @poll.questions.root_questions.where.not(id: @question.id)
    end

    def call
      CSV.generate(headers: false, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << headers

        @other_poll_questions.each do |question|
          cells_for(question).each { |cell| csv << row(cell) }
        end
      end
    end

    private

      def headers
        headers = []
        headers.push(question_title(@question))
        headers.push("Antworten")
        base_cells.each do |cell|
          headers.push("#{cell.column_label} (#{cell.total})")
          headers.push("%")
        end
        headers
      end

      def row(cell)
        row = []
        row.push(cell.question_label)
        row.push(cell.answer_label)

        base_cells.each do |base_cell|
          voter_ids = base_cell.votes.select(:author_id)
          count = cell.votes.where(author_id: voter_ids).sum(:answer_weight)
          all = cell.question_votes.where(author_id: voter_ids).sum(:answer_weight)

          row.push count
          row.push number_to_percentage(
                     all.zero? ? 0 : count * 100.0 / all,
                     precision: 2,
                     strip_insignificant_zeros: true,
                     separator: ",",
                     format: "%n%"
                   )
        end

        row
      end

      def base_cells
        @base_cells ||= @question.matrix_question? ? matrix_cells(@question) : answer_cells(@question)
      end

      def cells_for(question)
        if question.matrix_question?
          matrix_cells(question)
        elsif question.nested_questions.any?
          question.nested_questions.flat_map { |nested_question| answer_cells(nested_question) }
        else
          answer_cells(question)
        end
      end

      def answer_cells(question)
        question.question_answers.map do |question_answer|
          Cell.new(question_label: question_title(question),
                   answer_label: question_answer.title,
                   column_label: question_answer.title,
                   total: question_answer.total_votes,
                   votes: Poll::Answer.where(question_answer_id: question_answer.id),
                   question_votes: Poll::Answer.where(question_id: question.id))
        end
      end

      def matrix_cells(question)
        question.rows.flat_map do |matrix_row|
          question.question_answers.map do |question_answer|
            votes = Poll::Answer.where(question_answer_id: question_answer.id, row_id: matrix_row.id)
            booth = ::Poll::PartialResult.where(question_answer_id: question_answer.id, row_id: matrix_row.id)

            Cell.new(question_label: "#{question_title(question)}: #{matrix_row.title}",
                     answer_label: question_answer.title,
                     column_label: "#{matrix_row.title}: #{question_answer.title}",
                     total: votes.sum(:answer_weight) + booth.sum(:amount),
                     votes: votes,
                     question_votes: Poll::Answer.where(question_id: question.id, row_id: matrix_row.id))
          end
        end
      end

      def question_title(question)
        if question.parent_question.present?
          "#{question.title} (#{question.parent_question.title})"
        else
          question.title
        end
      end
  end
end
