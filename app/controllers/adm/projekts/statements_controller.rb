# Corrections of single statements, one on its own page or several at once.
class Adm::Projekts::StatementsController < Adm::Projekts::BaseController
  include Adm::Projekts::EvaluationStatementsAccess

  before_action :refuse_during_run
  before_action :set_statement, only: %i[edit update]

  def edit
    @correction = correction
    prepare_page
  end

  def update
    @correction = correction(params.expect(statement: ::EvaluationStatements::Correction::ATTRIBUTES))

    if @correction.save
      redirect_to edit_adm_projekts_phase_statement_path(@projekt_phase, @statement),
                  notice: t(".saved"), status: :see_other
    else
      prepare_page
      render :edit, status: :unprocessable_entity
    end
  end

  # target: the id of a theme, or what to do with the chosen statements.
  def move
    statements = current_statements(Array(params[:statement_ids]))
    theme_id = params[:target].to_s[/\A\d+\z/]
    theme = @projekt_phase.evaluation_themes.find_by(id: theme_id) if theme_id
    count = statements.count
    return redirect_to_list(alert: t(".choose")) if count.zero?

    case params[:target]
    when "dismiss" then statements.kept.update_all(dismissed_at: Time.current, updated_at: Time.current)
    when "restore" then restore(statements)
    when "none" then assign(statements, nil)
    else
      return redirect_to_list(alert: t(".choose")) unless theme

      assign(statements, theme)
    end

    redirect_to_list(notice: t(".done", count: count))
  end

  private

    def set_statement
      @statement = current_statements(params[:id]).first

      redirect_gone unless @statement
    end

    # Those of this phase that still fit their text.
    def current_statements(ids)
      ::EvaluationStatements::Overview.new(@projekt_phase, only: ids).statements.where(id: ids)
    end

    def correction(attributes = {})
      @passage = overview.passages([@statement]).sole
      ::EvaluationStatements::Correction.new(@statement, @passage.text, themes, attributes)
    end

    def prepare_page
      @themes = themes
      @breadcrumbs = statement_breadcrumbs({ name: t("adm.projekts.statements.edit.title") })
      @back_button_url = theme_or_list_page
    end

    def themes
      @themes ||= @projekt_phase.evaluation_themes.order(:title).to_a
    end

    def theme_or_list_page
      theme = themes.find { it.id == @statement.evaluation_theme_id }
      return statements_page(view: "dismissed") if @statement.dismissed_at
      return statements_page(view: "unassigned") unless theme

      adm_projekts_phase_evaluation_theme_path(@projekt_phase, theme)
    end

    def assign(statements, theme)
      statements.kept.update_all(evaluation_theme_id: theme&.id, assigned_at: Time.current,
                                 edited_at: Time.current, updated_at: Time.current)
    end

    # Back into its theme, where it counts as new if the theme was approved.
    def restore(statements)
      ids = statements.dismissed.ids
      EvaluationStatement.where(id: ids).update_all(dismissed_at: nil, updated_at: Time.current)
      EvaluationStatement.where(id: ids).where.not(evaluation_theme_id: nil)
                         .update_all(assigned_at: Time.current)
    end

    def redirect_to_list(**flash)
      redirect_back_or_to statements_page, allow_other_host: false, status: :see_other, **flash
    end
end
