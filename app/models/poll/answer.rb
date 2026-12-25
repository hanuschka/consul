class Poll::Answer < ApplicationRecord
  include VotesAQuestionAnswer

  audited if: :audit_changes?

  belongs_to :question, -> { with_hidden }, inverse_of: :answers
  belongs_to :author, ->   { with_hidden }, class_name: "User", inverse_of: :poll_answers
  belongs_to :row, class_name: "Poll::Question::Row", optional: true, inverse_of: :answers

  has_many :map_points, class_name: "Poll::Answer::MapPoint", foreign_key: :poll_answer_id,
                        inverse_of: :answer, dependent: :destroy

  delegate :poll, :poll_id, to: :question
  delegate :map_points?, to: :question, allow_nil: true

  validates :question, presence: true
  validates :author, presence: true
  validates :answer, presence: true, unless: :map_points?
  validates :question_answer, presence: true, unless: :map_points?
  validates :answer_weight, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :row_matches_question
  validate :max_votes

  # The weight arrives with the request, so it is settled here, where every way of
  # voting saves its answer, and not in the forms that offer it.
  before_validation :count_as_one_vote, unless: :weighted?

  scope :by_author, ->(author_id) { where(author_id: author_id) }
  scope :by_question, ->(question_id) { where(question_id: question_id) }

  def save_and_record_voter_participation
    transaction do
      touch if persisted?
      save!
      Poll::Voter.find_or_create_by!(user: author, poll: poll, origin: "web")
    end
  end

  def destroy_and_remove_voter_participation
    transaction do
      destroy!

      if author.poll_answers.where(question_id: poll.question_ids).none?
        Poll::Voter.find_by(user: author, poll: poll, origin: "web").destroy!
      end
    end
  end

  private

    def weighted?
      question&.votation_type&.multiple_with_weight?
    end

    def count_as_one_vote
      self.answer_weight = 1
    end

    def max_votes
      return if !question || question&.unique? || question.votation_type&.rating_scale?
      return if map_points?
      return if answer_weight.nil?

      author.lock!

      used_weight = question.answers.by_author(author)
        .where(row_id: row_id)
        .where.not(id: id)
        .where.not(question_answer_id: question_answer_id)
        .sum(:answer_weight)

      available_weight = [question.max_votes - used_weight,
                          question.votation_type.max_votes_per_answer].compact.min

      if answer_weight > available_weight
        errors.add(:base, I18n.t("poll_answers.max_votes_exceeded"))
      end
    end

    def row_matches_question
      if question&.votation_type&.matrix?
        errors.add(:row, :blank) if row.blank?
        errors.add(:row, :invalid) if row.present? && row.question_id != question_id
      elsif row_id.present?
        errors.add(:row, :present)
      end
    end

    def audit_changes?
      officing_manager_id.present?
    end
end
