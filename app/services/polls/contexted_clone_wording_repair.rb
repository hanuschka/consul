# Gives the contexted clones of a poll the wording of their template again.
#
# A clone is made as a copy of its template, but machine translation used to
# rewrite the authored language of a fresh copy from one of its translations.
# Rebuilding the clones would discard the votes cast on them, so this corrects
# the wording in place. Where nothing shows which option of the clone belongs to
# which option of the template and votes are at stake, the clone is left alone
# and listed in `unresolved`.
class Polls::ContextedCloneWordingRepair < ApplicationService
  Change = Struct.new(:record, :locale, :attribute, :from, :to, keyword_init: true)
  Report = Struct.new(:changes, :unresolved, keyword_init: true)

  def initialize(poll:, apply: false)
    @poll = poll
    @apply = apply
    @changes = []
    @unresolved = []
  end

  def call
    clones = poll.questions.where.not(contexted_clone_of_poll_question_id: nil)

    clones.includes(:contexted_clone_of).order(:id).each do |clone|
      template = clone.contexted_clone_of
      next if template.nil?

      pairs = question_pairs(template, clone)
      pairs ? restore_all(pairs) : unresolved << clone
    end

    Report.new(changes: changes, unresolved: unresolved)
  end

  private

    attr_reader :poll, :apply, :changes, :unresolved

    # The question with its rows, its answers and its sub-questions, each as
    # [template, clone]; nil as soon as one of them cannot be told apart.
    def question_pairs(template, clone)
      return if template.votation_type&.vote_type != clone.votation_type&.vote_type

      votes = votes_on?(clone)
      rows = pair(template.rows, clone.rows, votes: votes)
      answers = pair(template.question_answers, clone.question_answers, votes: votes)
      nested = nested_pairs(template, clone)
      return if rows.nil? || answers.nil? || nested.nil?

      [[template, clone], *rows, *answers, *nested]
    end

    def nested_pairs(template, clone)
      votes = clone.nested_questions.any? { |question| votes_on?(question) }
      pairs = pair(template.nested_questions, clone.nested_questions, votes: votes)
      return if pairs.nil?

      nested = pairs.map { |sub_template, sub_clone| question_pairs(sub_template, sub_clone) }
      nested.flatten(1) if nested.none?(&:nil?)
    end

    def votes_on?(question)
      Poll::Answer.where(question_id: question.id).exists? ||
        Poll::PartialResult.where(question_id: question.id).exists?
    end

    # What still shares a title in one of the languages belongs together, the rest
    # follows by position. The template may have been reordered since: with votes the
    # position only counts when the pairs known by title confirm it.
    def pair(templates, clones, votes:)
      templates = templates.to_a
      clones = clones.to_a
      return if templates.size != clones.size

      known = pairs_by_title(templates, clones)
      rest = (templates - known.map(&:first)).zip(clones - known.map(&:last))

      known + rest if rest.size <= 1 || !votes || same_order?(known, rest, templates, clones)
    end

    def pairs_by_title(templates, clones)
      candidates = templates.index_with do |template|
        clones.select { |clone| titles(template).intersect?(titles(clone)) }
      end

      candidates.filter_map do |template, matches|
        next unless matches.one?

        [template, matches.first] if candidates.values.count { |others| others.include?(matches.first) } == 1
      end
    end

    def same_order?(known, rest, templates, clones)
      known.any? && (known + rest).all? do |template, clone|
        templates.index(template) == clones.index(clone)
      end
    end

    def titles(record)
      record.translations.filter_map { |row| [row.locale.to_s, row.title] if row.title.present? }
    end

    def restore_all(pairs)
      found = pairs.flat_map { |template, clone| differences(template, clone) }
      changes.concat(found)
      return unless apply

      MachineTranslation.suppress do
        ActiveRecord::Base.transaction { found.each { |change| restore(change) } }
      end
    end

    def differences(template, clone)
      template.translations.flat_map do |row|
        present = clone.translations.find { |candidate| candidate.locale == row.locale }

        template.class.translated_attribute_names.filter_map do |name|
          from = present&.read_attribute(name)
          to = row.read_attribute(name)
          next if from.presence == to.presence

          Change.new(record: clone, locale: row.locale, attribute: name, from: from, to: to)
        end
      end
    end

    def restore(change)
      row = change.record.translations.find_or_initialize_by(locale: change.locale)
      row[change.attribute] = change.to
      row.save!

      restore_votes(change) if change.record.is_a?(Poll::Question::Answer) && change.attribute == :title
    end

    # A vote keeps the title it was cast on, which exports and the ballot read.
    def restore_votes(change)
      return if change.from.blank?

      [Poll::Answer, Poll::PartialResult].each do |model|
        model.where(question_answer_id: change.record.id, answer: change.from).update_all(answer: change.to)
      end
    end
end
