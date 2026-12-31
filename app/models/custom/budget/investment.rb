load Rails.root.join("app", "models", "budget", "investment.rb")

class Budget
  class Investment < ApplicationRecord
    include OnBehalfOfSubmittable
    include Labelable
    include Sentimentable
    include Memoable
    include ConditionallyVotable
    include SimilarContributionsCheckable
    include MarkedAreasValidation
    include EvaluationSourceable
    include ::SavableAsDraft

    default_scope { where(draft: false) }

    DEFAULT_ORDERS = %w[
      random total_votes ballot_line_weight newest comments_count
    ].freeze

    # Online and physical supports of a proposal, for queries grouped by budget_investments.id.
    TOTAL_VOTES_SQL = <<~SQL.squish.freeze
      COALESCE(SUM(CASE WHEN votes.conditional = false THEN votes.vote_weight ELSE 0 END), 0)
      + COALESCE(budget_investments.physical_votes, 0)
    SQL

    delegate :projekt, :find_or_create_stats_version, :show_percentage_values_only?, to: :budget
    delegate :projekt_phase, to: :budget, allow_nil: true

    delegate :approximated_address, to: :map_location, allow_nil: true

    has_many :budget_ballot_lines, class_name: "Budget::Ballot::Line"
    belongs_to :masterportal_pin, optional: true
    has_many :field_assignments, class_name: "Budget::FieldAssignment", inverse_of: :investment,
                                 dependent: :delete_all

    scope :seen, -> { where.not(ignored_flag_at: nil) }
    scope :unseen, -> { where(ignored_flag_at: nil) }
    scope :preselected, -> { where(preselected: true) }
    scope :not_preselected, -> { where(preselected: false) }
    scope :masterportal_linked, -> { where.not(masterportal_pin_id: nil) }
    scope :user_created, -> { where(masterportal_pin_id: nil) }
    # Those whose result everybody may see, and those that still count as under review.
    scope :with_public_feasibility, ->(result) { valuation_finished.where(feasibility: result) }
    scope :without_public_feasibility, -> do
      where("budget_investments.valuation_finished IS NOT TRUE OR " \
            "budget_investments.feasibility = 'undecided'")
    end

    enum :implementation_performer, { city: 0, user: 1 }

    # What the administration found out in the valuating step, told apart from the note of the
    # criteria check (valuator_explanation). An editor left empty still sends markup: no result then.
    normalizes :review_result, with: ->(html) do
      fragment = Nokogiri::HTML.fragment(html)
      html if fragment.text.gsub(/[[:space:]]/, "").present? || fragment.at_css("img, iframe").present?
    end

    scope :sort_by_newest, -> { reorder(created_at: :desc) }

    # validates :terms_of_service, acceptance: { allow_nil: false }, on: :create
    validates :resource_terms, acceptance: { allow_nil: false }, on: :create #custom
    validate :description_sanitized #custom
    validates :external_source, presence: true, if: :external_id?
    validates :external_id, uniqueness: { scope: [:budget_id, :external_source] }, allow_nil: true

    def self.sort_by_total_votes
      left_joins(:votes_for)
        .group("budget_investments.id")
        .order(Arel.sql("#{TOTAL_VOTES_SQL} DESC"))
    end

    def self.sort_by_ballot_line_weight
      left_joins(budget_ballot_lines: :ballot)
        .group("budget_investments.id")
        .order(Arel.sql("COALESCE(SUM(CASE WHEN budget_ballots.conditional = false THEN budget_ballot_lines.line_weight ELSE 0 END), 0) DESC"))
        .order(id: :desc)
    end

    def register_selection(user, vote_weight = nil)
      add_support(user, vote_weight) if selectable_by?(user)
    end

    # Every total adds up the weights, so only the ones the page offers count.
    # A request without a weight is a single support.
    def add_support(user, vote_weight = nil)
      weight = vote_weight.blank? ? 1 : Integer(vote_weight, exception: false)

      vote_by(voter: user, vote: "yes", vote_weight: weight) if weight.in?(offered_support_weights)
    end

    def offered_support_weights
      budget.distributed_voting? ? [1, 2, 3] : [1]
    end

    def assigned_value(field)
      field_assignments.find { |assignment| assignment.field_id == field.id }&.value
    end

    # Takes the chosen value per field, both as ids, and an empty value to clear the field.
    # False, with nothing saved, when a value has been deleted in the meantime.
    def update_field_assignments(value_ids)
      saved = false

      transaction do
        saved = budget.assignment_fields.all? do |field|
          !value_ids.key?(field.id.to_s) || assign_field_value(field, value_ids[field.id.to_s])
        end
        raise ActiveRecord::Rollback unless saved
      end

      field_assignments.reset
      saved
    end

    def sentiment_required?
      super && masterportal_pin_id.blank?
    end

    def total_supporters
      votes_for.where(conditional: false).joins("INNER JOIN users ON voter_id = users.id").count
    end

    def total_votes
      votes_for.where(conditional: false).sum(:vote_weight) + physical_votes.to_i
    end

    def total_ballot_votes
      budget_ballot_lines.joins(:ballot).where(budget_ballots: { conditional: false }).sum(:line_weight)
    end

    def total_ballot_votes_percentage
      return 0 if total_ballot_votes.zero?

      (total_ballot_votes.to_f / heading.total_ballot_votes.to_f) * 100.0
    end

    def permission_problem(user, location: nil)
      budget.projekt_phase.permission_problem(user, location:)
    end

    def conditional_vote_confirmable_for?(user)
      budget.selecting? && reason_for_not_being_selectable_by(user).blank?
    end

    def comments_allowed?(user)
      return false if unfeasible? && valuation_finished?

      permission_problem(user).nil?
    end

    def permission_problem_keys_allowing_ballot_line_deletion
      [:not_enough_available_votes, :not_enough_money]
    end

    # The parts staff fill in one after the other while the budget moves on. The proposal page and the
    # list of proposals lock them alike.
    def part_editable?(part)
      case part.to_s
      when "feasibility" then budget.accepting_or_later?
      when "pricing" then budget.valuating_or_later? || feasible_in_database?
      when "selection" then budget.selection_open?
      when "field_assignments" then budget.assignment_fields.to_a.any?
      else false
      end
    end

    def final_winner?
      selected? && !incompatible? && winner?
    end

    def feasibility_email_due?
      (feasible? || unfeasible?) && valuation_finished? && email_on_feasibility_pending?
    end

    def send_feasibility_email
      return unless feasibility_email_due?

      if unfeasible?
        Mailer.budget_investment_unfeasible(self).deliver_later
      elsif feasible_with_changes?
        Mailer.budget_investment_feasible_with_changes(self).deliver_later
      else
        Mailer.budget_investment_feasible(self).deliver_later
      end

      update_column(:email_on_feasibility_sent_at, Time.zone.now)
    end

    def selection_email_due?
      feasible? && selection_news? && !budget.reviewing_ballots? && !budget.finished?
    end

    def send_selection_email
      return unless selection_email_due?
      return update_column(:selection_email_deferred, true) unless valuation_finished? && selection_announced?

      if selected?
        Mailer.budget_investment_selected(self).deliver_later
      else
        Mailer.budget_investment_unselected(self).deliver_later
      end
      update_columns(email_on_selected_sent_at: Time.zone.now, selection_email_deferred: false,
                     rejection_email_sent_at: selected? ? nil : Time.zone.now)
    end

    # The result of the review as everybody may see it: saved, it stays with the administration
    # until the valuation is finished.
    def public_feasibility
      valuation_finished? ? feasibility : "undecided"
    end

    # Whether the current selection is news to the author. rejection_email_sent_at is set while a rejection
    # is the last thing they were told, by the preselection or the selection: no second one follows then,
    # but a selection after all does.
    def selection_news?
      rejected = rejection_email_sent_at.present?

      selected? ? email_on_selected_pending? || rejected : email_on_selected_pending? && !rejected
    end

    # Whether the author may hear about the selection yet, see Budget#non_selection_public?.
    def selection_announced?
      selected? ? budget.selection_public? : budget.non_selection_public?
    end

    def publicly_selected?
      selected? && budget.selection_public?
    end

    # The note of the criteria check as everybody may read it, held back like the result it explains.
    def public_valuator_explanation
      valuator_explanation if valuation_finished?
    end

    def should_show_feasibility_explanation?
      feasible? &&
        selected? &&
        valuation_finished? &&
        valuator_explanation.present?
    end

    def should_show_changes_explanation?
      feasible_with_changes? &&
        valuation_finished? &&
        valuator_explanation.present?
    end

    private

      def assign_field_value(field, value_id)
        assignment = field_assignments.find_or_initialize_by(field: field)
        return assignment.new_record? || assignment.destroy if value_id.blank?

        value = field.values.find_by(id: value_id)
        value.present? && assignment.update(value: value)
      end
  end
end
