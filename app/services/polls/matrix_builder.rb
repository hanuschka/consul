# Keeps the rows and answers of a matrix question in step with two lists (CON-3628):
# the rows, one per line, become the nested questions of the bundle, the answers, one
# per line, the answers of every row, all with the same kind of choice.
#
# Existing records are kept where a line matches them: first by the exact title, then
# the lines left over are paired in order with the records left over (a rename). Further
# lines are created, further records removed. Votes are matched by the title of the
# answer and stay with their row, so once a live poll has voters, rows and answers are
# neither renamed nor removed and the kind of choice stays; rows and answers can still be
# added.
#
# A row another question is contextualized by is not removed. When answers of such a
# row are removed, the clones of that question go first (they point to the answers);
# the caller rebuilds them afterwards from contextualized_dependents.
#
# Nothing is written unless everything can be written (errors holds what stopped it).
class Polls::MatrixBuilder
  ROW_TITLE_MINIMUM = 4
  TEMPORARY_ORDER = 10_000

  attr_reader :bundle, :errors

  def self.lines(value)
    list = value.is_a?(Array) ? value : value.to_s.split(/\r?\n/)
    list.map { |line| line.to_s.strip }.compact_blank
  end

  def initialize(bundle, rows:, answers:, vote_type:, max_votes: nil, mandatory: false)
    @bundle = bundle
    @rows = self.class.lines(rows)
    @answers = self.class.lines(answers)
    @vote_type = vote_type.to_s
    @max_votes = multiple? ? max_votes.to_i : nil
    @mandatory = ActiveModel::Type::Boolean.new.cast(mandatory) || false
    @errors = []
  end

  def call
    @errors = input_errors
    @errors = [:locked] if errors.empty? && locked_change?
    @errors = [:rows_in_use] if errors.empty? && removes_row_in_use?
    return false if errors.any?

    ActiveRecord::Base.transaction do
      sync_rows
    rescue ActiveRecord::RecordInvalid, ActiveRecord::InvalidForeignKey
      @errors = [:invalid]
      raise ActiveRecord::Rollback
    end

    bundle.nested_questions.reset
    errors.empty?
  end

  # The questions of the poll contextualized by one of the rows: their clones follow
  # the answers of the row and are rebuilt after a change.
  def contextualized_dependents
    bundle.poll.questions.where(contextualize_by_poll_question_id: bundle.nested_questions.select(:id))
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
      list << :vote_type unless Poll::Question::MATRIX_VOTE_TYPES.include?(vote_type)
      list << :max_votes if multiple? && answers.size >= 2 && !max_votes.between?(2, answers.size)
      list
    end

    def existing_rows
      @existing_rows ||= bundle.nested_questions.reload.to_a
    end

    def row_pairs
      @row_pairs ||= pair(rows, existing_rows)
    end

    # [[line, record or nil], ...] in the order of the lines, and the records left over.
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
      return false if bundle.poll.safe_to_delete_answer?

      pairs, removed_rows = row_pairs
      return true if removed_rows.any?

      pairs.any? do |line, row|
        next false if row.nil?
        next true if row.title != line || row.vote_type != vote_type

        answer_pairs, removed_answers = pair(answers, ordered_answers(row))
        removed_answers.any? ||
          answer_pairs.any? { |answer_line, answer| answer && answer.title != answer_line }
      end
    end

    def removes_row_in_use?
      _pairs, removed_rows = row_pairs
      removed_rows.any? { |row| row.contextualized_dependents.exists? }
    end

    def ordered_answers(row)
      row.question_answers.sort_by(&:given_order)
    end

    def sync_rows
      pairs, removed_rows = row_pairs
      removed_rows.each(&:destroy!)

      orders = row_orders(pairs)
      pairs.each_with_index do |(line, row), index|
        row ||= bundle.nested_questions.build(poll: bundle.poll, author: bundle.author)
        apply_row(row, line, orders[index])
        sync_answers(row)
      end
    end

    # The rows keep the positions they had, in the new order; new rows come after
    # every question of the poll, as a new question in the administration does.
    def row_orders(pairs)
      kept = pairs.filter_map { |_line, row| row&.given_order }.sort
      next_free = bundle.poll.questions.maximum(:given_order).to_i
      kept = kept.uniq.size == kept.size ? kept : []

      pairs.each_index.map { |index| kept[index] || (next_free += 1) }
    end

    def apply_row(row, line, order)
      row.title = line
      row.given_order = order
      row.answer_mandatory = mandatory
      row.show_images = false
      row.randomize_answers = false
      row.answers_in_columns = false
      votation_type = row.votation_type || row.build_votation_type
      votation_type.vote_type = vote_type
      votation_type.max_votes = max_votes
      row.save!
    end

    def sync_answers(row)
      answer_pairs, removed_answers = pair(answers, ordered_answers(row))
      if removed_answers.any?
        row.contextualized_dependents.each { |dependent| dependent.contexted_clones.each(&:really_destroy!) }
      end
      removed_answers.each(&:destroy!)

      kept = answer_pairs.filter_map(&:last)
      kept.each_with_index { |answer, index| answer.update_column(:given_order, TEMPORARY_ORDER + index) }

      answer_pairs.each_with_index do |(line, answer), index|
        if answer
          answer.title = line
          answer.given_order = index + 1
          answer.save!
        else
          row.question_answers.create!(title: line, given_order: index + 1)
        end
      end

      row.question_answers.reset
    end
end
