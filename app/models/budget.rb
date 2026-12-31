class Budget < ApplicationRecord
  include Measurable
  include Sluggable
  include StatsVersionable
  include Reportable
  include Imageable

  translates :name, :main_link_text, :main_link_url, touch: true
  include Globalizable
  include MachineTranslatable

  # class Translation
  #   validate :name_uniqueness_by_budget

  #   def name_uniqueness_by_budget
  #     if Budget.joins(:translations)
  #              .where(name: name)
  #              .where.not("budget_translations.budget_id": budget_id).any?
  #       errors.add(:name, I18n.t("errors.messages.taken"))
  #     end
  #   end
  # end

  CURRENCY_SYMBOLS = %w[€ $ £ ¥].freeze
  VOTING_STYLES = %w[knapsack approval distributed].freeze

  validates_translation :name, presence: true
  validates_translation :main_link_url, presence: true, unless: -> { main_link_text.blank? }
  validates :phase, inclusion: { in: ->(*) { Budget::Phase::PHASE_KINDS }}
  validates :currency_symbol, presence: true
  validates :slug, presence: true, format: /\A[a-z0-9\-_]+\z/
  validates :voting_style, inclusion: { in: ->(*) { VOTING_STYLES }}

  has_many :investments, dependent: :destroy
  has_many :ballots, dependent: :destroy
  # has_many :groups, dependent: :destroy
  # has_many :headings, through: :groups
  has_many :lines, through: :ballots, class_name: "Budget::Ballot::Line"
  has_many :phases, class_name: "Budget::Phase"
  has_many :budget_administrators, dependent: :destroy
  has_many :administrators, through: :budget_administrators
  has_many :budget_valuators, dependent: :destroy
  has_many :valuators, through: :budget_valuators

  has_one :poll
  has_many :linked_polls, -> { with_hidden }, class_name: "Poll", dependent: :nullify, inverse_of: :budget

  after_create :generate_phases
  accepts_nested_attributes_for :phases

  scope :published, -> { where(published: true) }
  scope :drafting,  -> { where.not(id: published) }
  scope :informing, -> { select(&:informing?) }
  scope :accepting, -> { select(&:accepting?) }
  scope :reviewing, -> { select(&:reviewing?) }
  scope :selecting, -> { select(&:selecting?) }
  scope :valuating, -> { select(&:valuating?) }
  scope :accepting_or_later, -> { select(&:accepting_or_later?) }
  scope :valuating_or_later, -> { select(&:valuating_or_later?) }
  scope :publishing_prices, -> { select(&:publishing_prices?) }
  scope :balloting, -> { select(&:balloting?) }
  scope :reviewing_ballots, -> { select(&:reviewing_ballots?) }
  scope :finished, -> { select(&:finished?) }

  class << self; undef :open; end
  scope :open, -> { where.not(phase: "finished") }

  def self.current
    published.order(:created_at).last
  end

  def self.process_preselected_investments
    where(phase: "selecting").find_each do |budget|
      next unless budget.preselection_due?

      budget.update_column(:phase, "valuating")
      budget.update_preselected_investments
    end
  end

  # Leaves a budget alone whose preselection is still due: that one is recognised by the cached phase,
  # so moving it on here first would skip the preselection and its emails.
  def self.update_cached_current_phase
    where.not(phase: "finished").find_each do |budget|
      budget.update_cached_current_phase unless budget.preselection_due?
    end
    # Cached as finished although its dates say otherwise, e.g. because they were moved later on.
    where(phase: "finished").find_each do |budget|
      budget.update_cached_current_phase if budget.not_started? || budget.running_stage.present?
    end
  end

  # The support phase has given way to the valuation and nobody was preselected yet. A valuation of a few
  # minutes can be over before the job runs, so one that ended within the last day counts too.
  def preselection_due?
    return false unless phase == "selecting"
    return true if current_phase.kind == "valuating"

    valuation_ended_at = phases.published.valuating&.ends_at
    publishing_prices_or_later? && valuation_ended_at.present? &&
      valuation_ended_at.between?(1.day.ago, Time.current)
  end

  def current_phase
    @current_phase ||= running_stage || stage_out_of_range || phases.first
  end

  # The stage that runs at this minute, nil before the first, after the last and in a gap.
  def running_stage
    phases.published.where("starts_at <= :now AND ends_at > :now", now: Time.current).last
  end

  # Before any of its stages begins nothing runs yet: nobody can take part, nothing is decided.
  def not_started?
    return @not_started if defined?(@not_started)

    @not_started = earliest_stage&.starts_at.present? && earliest_stage.starts_at.future?
  end

  def current_phase_index
    Budget::Phase::PHASE_KINDS.index(current_phase.kind) + 1
  end

  def published_phases
    phases.published.order(:id)
  end

  def starts_at
    phases.published.first&.starts_at
  end

  def ends_at
    phases.published.last&.ends_at
  end

  def description
    description_for_phase(phase)
  end

  def description_for_phase(phase)
    if phases.exists? && phases.send(phase).description.present?
      phases.send(phase).description
    else
      send("description_#{phase}")
    end
  end

  def self.title_max_length
    80
  end

  def publish!
    update!(published: true)
  end

  def drafting?
    !published?
  end

  def informing?
    current_phase&.kind == "informing"
  end

  def accepting?
    running?("accepting")
  end

  def reviewing?
    running?("reviewing")
  end

  def selecting?
    running?("selecting")
  end

  def valuating?
    running?("valuating")
  end

  def publishing_prices?
    running?("publishing_prices")
  end

  def balloting?
    running?("balloting")
  end

  def reviewing_ballots?
    running?("reviewing_ballots")
  end

  def finished?
    running?("finished")
  end

  def published_prices?
    Budget::Phase::PUBLISHED_PRICES_PHASES.include?(phase)
  end

  def accepting_or_later?
    current_phase&.accepting_or_later?
  end

  def selecting_or_later?
    current_phase&.selecting_or_later?
  end

  def valuating_or_later?
    current_phase&.valuating_or_later?
  end

  def publishing_prices_or_later?
    current_phase&.publishing_prices_or_later?
  end

  def balloting_or_later?
    current_phase&.balloting_or_later?
  end

  def balloting_finished?
    balloting_or_later? && !balloting?
  end

  def single_group?
    # groups.one?
    true
  end

  def single_heading?
    # single_group? && headings.one?
    true
  end

  def heading_price(heading)
    heading.price || -1
  end

  # Money reads "40.000 Euro" wherever the budget names it; another currency keeps its sign.
  def formatted_amount(amount)
    ActionController::Base.helpers.number_to_currency(amount,
                                                      precision: 0,
                                                      locale: I18n.locale,
                                                      unit: currency_symbol == "€" ? "Euro" : currency_symbol,
                                                      format: "%n %u",
                                                      delimiter: ( I18n.locale == :de ? '.' : ',' )
                                                     )
  end

  # The bare number of an amount, for a sentence that names the currency once.
  def formatted_number(amount)
    ActionController::Base.helpers.number_with_delimiter(amount.to_i,
                                                         delimiter: (I18n.locale == :de ? "." : ","))
  end

  def formatted_heading_price(heading)
    formatted_amount(heading_price(heading))
  end

  def investments_orders
    case phase
    when "accepting", "reviewing", "finished"
      %w[random]
    when "publishing_prices", "balloting", "reviewing_ballots"
      hide_money? ? %w[random] : %w[random price]
    else
      %w[random confidence_score]
    end
  end

  def investments_filters
    [
      ("winners" if finished?),
      ("selected" if publishing_prices_or_later? && !finished?),
      ("unselected" if publishing_prices_or_later?),
      ("not_unfeasible" if valuating?),
      ("unfeasible" if valuating_or_later?)
    ].compact
  end

  def email_selected
    investments.selected.order(:id).each do |investment|
      Mailer.budget_investment_selected(investment).deliver_later
    end
  end

  def email_unselected
    investments.unselected.order(:id).each do |investment|
      Mailer.budget_investment_unselected(investment).deliver_later
    end
  end

  def has_winning_investments?
    investments.winners.any?
  end

  def investments_milestone_tags
    investments.winners.map(&:milestone_tag_list).flatten.uniq.sort
  end

  def approval_voting?
    voting_style == "approval"
  end

  def show_money?
    !hide_money?
  end

  def update_preselected_investments
    return if max_preselected.to_i < 1

    investments.update_all(preselected: false)

    # Only proposals whose criteria check is finished: the others' authors have no result yet.
    candidates = investments.valuation_finished_feasible
    investments.where(id: top_voted_ids(candidates, max_preselected)).update_all(preselected: true)

    candidates.each do |investment|
      if investment.preselected?
        Mailer.budget_investment_preselected(investment).deliver_later
      else
        Mailer.budget_investment_not_preselected(investment).deliver_later
      end
      investment.update_column(:rejection_email_sent_at, investment.preselected? ? nil : Time.zone.now)
    end
  end

  def update_cached_current_phase
    current_phase_kind = current_phase.kind
    return if current_phase_kind == phase

    update_column(:phase, current_phase_kind)
  end

  private

    # The proposals with the most votes. All that are tied with the last place are in, even above the limit.
    def top_voted_ids(candidates, limit)
      votes = candidates.sort_by_total_votes.pluck(:id, Arel.sql(Budget::Investment::TOTAL_VOTES_SQL))
      last_place = votes.first(limit).last

      votes.select { |_id, total| total >= last_place.last }.map(&:first)
    end

    def running?(kind)
      !not_started? && current_phase&.kind == kind
    end

    def earliest_stage
      @earliest_stage ||= phases.published.order(:starts_at, :id).first
    end

    # The stage of a budget none of whose stages runs now: the first one while all of them
    # still lie ahead, otherwise the last one.
    def stage_out_of_range
      not_started? ? earliest_stage : phases.published.last
    end

    def generate_phases
      Budget::Phase::PHASE_KINDS.each do |phase|
        Budget::Phase.create(
          budget: self,
          kind: phase,
          name: I18n.t("budgets.phase.#{phase}"),
          prev_phase: phases&.last,
          starts_at: phases&.last&.ends_at || Date.current,
          ends_at: (phases&.last&.ends_at || Date.current) + 1.month
        )
      end
    end

    def generate_slug?
      slug.nil? || drafting?
    end
end
