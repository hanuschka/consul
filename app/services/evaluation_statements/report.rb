# The themes of a phase as a document: every theme with its figures, texts and
# statements, then the statements without a theme. Answers to the same calls as
# ProjektPhase::ClusteringReport, so the same exporters print both. Names nobody:
# a download may leave the administration.
class EvaluationStatements::Report
  Category = Data.define(:name, :counts_label, :notes, :subcategories)
  Entry = Data.define(:title, :quote, :url) do
    def author_name = nil
    def author_url = nil
  end

  SCOPE = "adm.projekts.evaluation_statements".freeze

  attr_reader :projekt_phase

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  def title
    "#{I18n.t("#{SCOPE}.report.title")} - #{projekt_phase.projekt.title}"
  end

  def filename(extension)
    [
      projekt_phase.projekt.title.parameterize,
      projekt_phase.title.parameterize,
      I18n.t("#{SCOPE}.report.filename")
    ].compact_blank.join("-") + ".#{extension}"
  end

  # The figures at the top as [number, label].
  def summary
    figures = overview.figures

    [
      figure(:contributions, overview.total),
      figure(:statements, figures.assigned + figures.unassigned),
      figure(:themes, themes.size),
      figure(:unassigned, figures.unassigned)
    ]
  end

  def categories
    @categories ||= [*themes.map { theme_category(it) }, unassigned_category].compact
  end

  # Every statement with the title of its theme, in the order of the document.
  def rows
    [*themes.map { [it.theme.title, passages_of(it.theme.id)] },
     [unassigned_title, passages_of(nil)]].flat_map do |theme_title, passages|
      passages.map { [theme_title, it] }
    end
  end

  def kind_name(statement)
    I18n.t("#{SCOPE}.kinds.#{statement.kind}")
  end

  def url_of(contribution)
    if contribution.is_a?(::Comment)
      Rails.application.routes.url_helpers.comment_url(contribution, **UrlOptions.default)
    else
      ProjektPhase::ClusteringReport.resource_url(contribution, **UrlOptions.default)
    end
  end

  private

    def overview
      @overview ||= EvaluationStatements::Overview.new(projekt_phase)
    end

    # Without the themes whose contributions no longer count: their texts may
    # still tell what was hidden.
    def themes
      overview.themes.select { it.statements_count.positive? }
    end

    # "12 Aussagen" is one text because of its plural; the documents print the
    # number in bold.
    def figure(key, count)
      I18n.t("#{SCOPE}.figures.#{key}", count: count).split(" ", 2)
    end

    def theme_category(entry)
      theme = entry.theme

      Category.new(
        name: theme.title,
        counts_label: [theme_figures(entry), (I18n.t("#{SCOPE}.report.draft") unless theme.approved?)]
                      .compact.join(" • "),
        notes: [
          theme.summary,
          (I18n.t("#{SCOPE}.report.response", text: theme.response) if theme.response.present?)
        ].compact_blank,
        subcategories: subcategories(passages_of(theme.id))
      )
    end

    def unassigned_category
      passages = passages_of(nil)
      return if passages.empty?

      Category.new(name: unassigned_title, notes: [], subcategories: subcategories(passages),
                   counts_label: I18n.t("#{SCOPE}.figures.statements", count: passages.size))
    end

    def unassigned_title
      I18n.t("#{SCOPE}.views.unassigned")
    end

    def theme_figures(entry)
      I18n.t("#{SCOPE}.theme_figures",
             statements: I18n.t("#{SCOPE}.figures.statements", count: entry.statements_count),
             people: I18n.t("#{SCOPE}.figures.people", count: entry.people_count))
    end

    def subcategories(passages)
      passages.group_by { it.statement.kind }.map do |_kind, of_kind|
        ProjektPhase::ClusteringReport::Subcategory.new(
          kind_name(of_kind.first.statement), of_kind.map { document_entry(it) }
        )
      end
    end

    def document_entry(passage)
      Entry.new(title: passage.statement.label, url: url_of(passage.contribution),
                quote: I18n.t("#{SCOPE}.report.quote", text: passage.quote.squish))
    end

    # By theme, nil for those without one, each in the order of the kinds.
    def passages_of(theme_id)
      @passages ||= load_passages
      @passages.fetch(theme_id, [])
    end

    def load_passages
      theme_ids = overview.themes.map { it.theme.id }
      kinds = EvaluationStatement.kinds.keys
      passages = overview.passages(overview.statements.kept.order(:id))
      preload_budgets(passages.map(&:contribution))

      passages.sort_by.with_index { |passage, index| [kinds.index(passage.statement.kind), index] }
              .group_by { |passage| theme_ids.find { it == passage.statement.evaluation_theme_id } }
    end

    def preload_budgets(contributions)
      investments = contributions.grep(::Budget::Investment).uniq

      ActiveRecord::Associations::Preloader.new(records: investments, associations: :budget).call
    end
end
