module CsvServices
  class PollQuestionAnswersStreetsExporter < CsvServices::BaseService
    require "csv"

    def initialize(question)
      @question = question
    end

    def call
      CSV.generate(headers: false, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << street_headers(@question)

        RegisteredAddress::Street.find_each do |street|
          csv << street_row(@question, street)
        end
      end
    end

    private

      def street_headers(question)
        columns.map(&:first).unshift(question.title)
      end

      def street_row(question, street)
        row = []
        row.push(street.name)

        columns.each do |(_title, conditions)|
          answer_count_by_street = question.answers
            .where(conditions)
            .joins(author: [registered_address: :registered_address_street])
            .where(registered_address_streets: { id: street.id })
            .count
          row.push answer_count_by_street
        end

        row
      end

      def columns
        @columns ||= if @question.matrix_question?
                       matrix_columns
                     else
                       @question.question_answers.map { |qa| [qa.title, { question_answer_id: qa.id }] }
                     end
      end

      def matrix_columns
        @question.rows.flat_map do |matrix_row|
          @question.question_answers.map do |qa|
            ["#{matrix_row.title}: #{qa.title}", { question_answer_id: qa.id, row_id: matrix_row.id }]
          end
        end
      end
  end
end
