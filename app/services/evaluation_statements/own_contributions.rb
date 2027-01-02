# What became of the contributions of one person in a phase, for that person to
# read: which approved themes their words went into and what was answered. Of
# everything that is not public only the fact is told, never a theme or a passage.
class EvaluationStatements::OwnContributions
  # themes: the public ones with a passage of this contribution, in the order of its text.
  # state: see #state.
  Entry = Data.define(:contribution, :title, :state, :approved_on, :themes)
  Theme = Data.define(:id, :title, :response, :passages)

  # Whether visitors can see the themes of the phase, and so can contributors.
  def self.available?(projekt_phase)
    projekt_phase.publicly_visible? &&
      projekt_phase.projekt&.page&.published? &&
      projekt_phase.public_evaluation_themes?
  end

  # The phases in which the person can see what became of their contributions.
  def self.all_of(user)
    return [] unless contributor?(user) && EvaluationStatements.enabled?

    ProjektPhase.active.frontend_visible
      .where(type: EvaluationStatements::PHASE_TYPES)
      .where(id: ProjektPhaseEvaluationVisibility.where(show_themes: true).select(:projekt_phase_id))
      .where(projekt_id: Projekt.visible_for(user).reorder(nil).select(:id))
      .includes(:projekt_phase_evaluation_visibility, projekt: :page)
      .map { new(it, user) }
      .select { it.any? && available?(it.projekt_phase) }
  end

  # A guest has no account to come back to.
  def self.contributor?(user)
    user.present? && !user.guest?
  end

  attr_reader :projekt_phase

  def initialize(projekt_phase, user)
    @projekt_phase = projekt_phase
    @user = user
  end

  def any?
    count.positive?
  end

  def count
    ids.size
  end

  # Hidden, withdrawn and not yet accepted ones are not in here.
  def include?(contribution)
    ids.include?(contribution.id)
  end

  # The newest first.
  def entries
    @entries ||= begin
      passages = public_themes.passages_in(contributions).group_by(&:contribution)

      EvaluationStatements::Overview.new(@projekt_phase).entries(ids).map do |entry|
        own_entry(entry, passages.fetch(entry.contribution, []))
      end
    end
  end

  private

    def ids
      # Without the translations, or one in two languages would count twice.
      @ids ||= contributions.except(:includes).reorder(created_at: :desc, id: :desc).ids
    end

    def public_themes
      EvaluationStatements::PublicThemes.new(@projekt_phase)
    end

    # Staff enter contributions of other people under their own account.
    def contributions
      all = EvaluationStatements.contributions(@projekt_phase)
      return all.none unless self.class.contributor?(@user)
      return all.where(user_id: @user.id) if all.klass == ::Comment

      all.where(author_id: @user.id, on_behalf_of: [nil, ""])
    end

    def own_entry(entry, passages)
      records = passages.map { it.statement.evaluation_theme }.uniq

      Entry.new(
        contribution: entry.contribution, title: entry.title, state: state(entry, passages),
        approved_on: records.map(&:approved_at).max&.to_date,
        themes: records.map { |record| theme(record, passages) }
      )
    end

    def theme(record, passages)
      Theme.new(
        id: record.id, title: record.title,
        response: (record.response if record.response_published?),
        passages: passages.select { it.statement.evaluation_theme_id == record.id }
      )
    end

    # :unread       not evaluated yet, or the evaluation failed
    # :edited       changed since it was evaluated
    # :no_statement evaluated, but nothing was found in it
    # :not_public   evaluated, but nothing of it is in a public theme
    # :partly       some of it is, some is not
    # :complete     all of it is
    def state(entry, passages)
      return entry.statements.size > passages.size ? :partly : :complete if passages.any?
      return :edited if entry.state == :edited
      return :unread unless entry.state == :read

      entry.statements.any? ? :not_public : :no_statement
    end
end
