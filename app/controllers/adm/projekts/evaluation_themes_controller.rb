# The themes of the statements of a phase: correct, approve, answer.
class Adm::Projekts::EvaluationThemesController < Adm::Projekts::BaseController
  include Adm::Projekts::EvaluationStatementsAccess

  PER_PAGE = 50

  before_action :refuse_during_run
  before_action :set_theme, except: %i[create approve_all]

  def show
    prepare_page
  end

  def create
    theme = @projekt_phase.evaluation_themes.new(title: theme_params[:title], origin: :manual)

    if theme.save
      redirect_to theme_page(theme), notice: t(".created")
    else
      redirect_to statements_page(view: "themes"), alert: theme.errors.full_messages.to_sentence
    end
  end

  def update
    @theme.assign_attributes(theme_params)
    @theme.edited_at = Time.current if @theme.title_changed? || @theme.summary_changed?
    @theme.response_author = (current_user if @theme.response) if @theme.response_changed?

    if @theme.save
      redirect_to theme_page(@theme), notice: t(".saved"), status: :see_other
    else
      prepare_page
      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    @theme.destroy!
    redirect_to statements_page(view: "themes"),
                notice: with_findings_hint(t(".deleted", title: @theme.title), @theme), status: :see_other
  end

  def approve
    @theme.approve!(current_user)
    redirect_back_or_to theme_page(@theme),
                        notice: t(".approved", title: @theme.title), allow_other_host: false
  end

  def withdraw_approval
    @theme.withdraw_approval!
    redirect_to theme_page(@theme),
                notice: with_findings_hint(t(".withdrawn", title: @theme.title), @theme)
  end

  def publish_response
    message = @theme.publish_response! ? { notice: t(".published") } : { alert: t(".empty") }
    redirect_to theme_page(@theme), **message
  end

  def withdraw_response
    @theme.withdraw_response!
    redirect_to theme_page(@theme), notice: t(".withdrawn")
  end

  # A theme without statements has nothing to approve.
  def approve_all
    themes = overview.themes.reject { it.statements_count.zero? || it.theme.approved? }
    EvaluationTheme.transaction { themes.each { it.theme.approve!(current_user) } }

    redirect_to statements_page(view: "themes"), notice: t(".approved", count: themes.size)
  end

  def merge
    other = @projekt_phase.evaluation_themes.where.not(id: @theme.id).find_by(id: params[:other_id])
    return redirect_to theme_page(@theme), alert: t(".choose") unless other

    @theme.merge_into!(other)
    redirect_to theme_page(other),
                notice: with_findings_hint(t(".merged", title: @theme.title), @theme, other)
  end

  private

    def set_theme
      @theme = @projekt_phase.evaluation_themes.find_by(id: params[:id])

      redirect_gone unless @theme
    end

    def prepare_page
      @entry = overview.themes.find { it.theme.id == @theme.id }
      @other_themes = overview.themes.map(&:theme).without(@theme)
      @pagy, page = pagy(overview.statements_of(@theme).order(:id), limit: PER_PAGE)
      @passages = overview.passages(page)
      @title = @theme.title_in_database
      @breadcrumbs = statement_breadcrumbs({ name: @title })
      @back_button_url = statements_page(view: "themes")
    end

    # The stored key findings do not follow when a theme they use loses its approval.
    def with_findings_hint(text, *themes)
      outdated = @projekt_phase.projekt_phase_evaluation&.outdated_key_findings_themes || []
      return text if (outdated.pluck("id") & themes.map(&:id)).empty?

      "#{text} #{t("adm.projekts.evaluation_themes.findings_hint")}"
    end

    def theme_page(theme)
      adm_projekts_phase_evaluation_theme_path(@projekt_phase, theme)
    end

    def theme_params
      params.expect(evaluation_theme: %i[title summary response])
    end
end
