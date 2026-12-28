class Polls::MatrixBuilder
  ROW_TITLE_MINIMUM = 4
  TEMPORARY_ORDER = 10_000
  VOTE_TYPES = %w[unique multiple].freeze

  attr_reader :question, :errors

  def self.lines(value)
    list = value.is_a?(Array) ? value : value.to_s.split(/\r?\n/)
    list.map { |line| line.to_s.strip }.compact_blank
  end

  def initialize(question, rows:, answers:, vote_type:, max_votes: nil, mandatory: false)
    @question = question
    @rows = self.class.lines(rows)
    @answers = self.class.lines(answers)
    @vote_type = vote_type.to_s
    @max_votes = multiple? ? max_votes.to_i : 1
    @mandatory = ActiveModel::Type::Boolean.new.cast(mandatory) || false
    @errors = []
  end

  def call
    @errors = input_errors
    @errors = [:locked] if errors.empty? && locked_change?
    return false if errors.any?

    ActiveRecord::Base.transaction do
      apply_question
      sync(question.rows, existing_rows, rows) { |row| remove_row(row) }
      sync(question.question_answers, existing_answers, answers, &:destroy!)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed, ActiveRecord::InvalidForeignKey
      @errors = [:invalid]
      raise ActiveRecord::Rollback
    end

    question.rows.reset
    question.question_answers.reset
    errors.empty?
  end

  private

    attr_reader :rows, :answers, :vote_type, :max_votes, :mandatory

    def multiple?
      vote_type == "multiple"
    end

    def input_errors
      list = []
      list << :rows_blank if rows.empty?
      list << :rows_duplicate if rows.uniq.size < rows.size
      list << :rows_too_short if rows.any? { |row| row.length < ROW_TITLE_MINIMUM }
      list << :answers_too_few if answers.size < 2
      list << :answers_duplicate if answers.uniq.size < answers.size
      list << :vote_type unless VOTE_TYPES.include?(vote_type)
      list << :max_votes if multiple? && answers.size >= 2 && !max_votes.between?(2, answers.size)
      list
    end

    def existing_rows
      @existing_rows ||= question.rows.reload.to_a
    end

    def existing_answers
      @existing_answers ||= question.question_answers.reload.sort_by(&:given_order)
    end

    def pair(lines, records)
      left = records.dup
      pairs = lines.map do |line|
        record = left.find { |candidate| candidate.title == line }
        left.delete(record) if record
        [line, record]
      end

      [pairs.map { |line, record| [line, record || left.shift] }, left]
    end

    def locked_change?
      return false if existing_rows.empty?
      return false if question.poll.safe_to_delete_answer?
      return true if question.votation_type.max_votes.to_i != max_votes

      [[rows, existing_rows], [answers, existing_answers]].any? do |lines, records|
        pairs, removed = pair(lines, records)
        removed.any? || pairs.any? { |line, record| record && record.title != line }
      end
    end

    def apply_question
      question.votation_type.max_votes = max_votes
      question.answer_mandatory = mandatory
      question.save!
    end

    def sync(association, records, lines, &remove)
      pairs, removed = pair(lines, records)
      removed.each(&remove)

      kept = pairs.filter_map(&:last)
      kept.each_with_index { |record, index| record.update_column(:given_order, TEMPORARY_ORDER + index) }

      pairs.each_with_index do |(line, record), index|
        record ||= association.build
        record.title = line
        record.given_order = index + 1
        record.save!
      end
    end

    def remove_row(row)
      Poll::Answer.where(row: row).delete_all
      Poll::PartialResult.where(row: row).delete_all
      row.destroy!
    end
end
