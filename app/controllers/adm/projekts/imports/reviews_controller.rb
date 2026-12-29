# The review step for an import the AI never touched. A copied Consul projekt
# arrives as a finished structure, so what the admin is asked before it is
# built is a plain form rather than a conversation — which is also what keeps
# this source working on an instance with the AI switched off.
class Adm::Projekts::Imports::ReviewsController < Adm::Projekts::BaseController
  include Adm::Projekts::ProjektImportScoped

  before_action :authorize_create
  before_action :find_projekt_import
  before_action :ensure_review_step!
  before_action :redirect_submitting_import, only: [:show, :execute]
  before_action :reject_template_update, only: :update

  def show
    if @projekt_import.from_template?
      assign_breadcrumbs

      render :template
      return
    end

    @review_form = ProjektImport::ReviewForm.from_overlay(@projekt_import.overlay)
    assign_form_context
  end

  def update
    @projekt_import.apply_overlay!(overlay_params)

    respond_to do |format|
      format.html do
        redirect_to adm_projekts_import_review_path(@projekt_import),
          notice: t("adm.projekts.imports.reviews.saved")
      end
      format.json { head :ok }
    end
  end

  # The overlay is saved before it is checked, as autosave would have done, so
  # a refused build loses nothing the admin typed.
  def execute
    if @projekt_import.from_template?
      start_submit
      return
    end

    @projekt_import.apply_overlay!(overlay_params)
    @review_form = ProjektImport::ReviewForm.from_overlay(@projekt_import.overlay)

    if !@review_form.valid?
      assign_form_context

      render :show, status: :unprocessable_entity
      return
    end

    start_submit
  end

  private

    def start_submit
      ProjektImports::StartSubmitService.call(projekt_import: @projekt_import)

      redirect_to adm_projekts_import_path(@projekt_import)
    end

    # What a template asked for is changed on its own form.
    def reject_template_update
      return if !@projekt_import.from_template?

      redirect_to edit_adm_projekts_import_template_details_path(@projekt_import)
    end

    def assign_form_context
      @overlay = @projekt_import.overlay
      @status_url = status_adm_projekts_import_path(@projekt_import)
      @execute_url = execute_adm_projekts_import_review_path(@projekt_import)
      @autosave_url = adm_projekts_import_review_path(@projekt_import)

      assign_breadcrumbs
    end

    def review_title
      return t("adm.projekts.templates.review.title") if @projekt_import.from_template?

      t("adm.projekts.imports.reviews.show.title")
    end

    def assign_breadcrumbs
      @breadcrumbs = [
        { name: t("adm.projekts.home.title"), url: adm_projekts_root_path },
        { name: t("adm.projekts.imports.index.title"), url: adm_projekts_imports_path },
        { name: review_title }
      ]
    end

    def authorize_create
      authorize [:adm, :projekts, Projekt], :create?
    end

    def find_projekt_import
      @projekt_import = visible_projekt_imports.find(params[:import_id])
    end

    # An AI-negotiated import belongs in the chat; a finished one has nothing
    # left to review.
    def ensure_review_step!
      if @projekt_import.ai_negotiated?
        redirect_to adm_projekts_import_chat_path(@projekt_import)
        return
      end

      return if !@projekt_import.completed?
      return if @projekt_import.projekt_id.blank?

      hand_over_warnings

      redirect_to projekt_path(@projekt_import.projekt_id)
    end

    # The poller reloads onto show when the import finishes, so that visit is
    # the one that carries the warnings on to the projekt. A background autosave
    # from a form left open must not use up the flash on the way.
    def hand_over_warnings
      return if action_name != "show"

      warnings_message = helpers.import_warnings_flash(
        @projekt_import,
        full_list_url: adm_projekts_import_warnings_path(@projekt_import)
      )
      return if warnings_message.blank?

      flash[:warning] = warnings_message
    end

    # The copy is already running: its progress is on the import's own page.
    # The form would only offer a button that starts it a second time, and a
    # resubmit from a cached copy must not rewrite the overlay it is reading.
    def redirect_submitting_import
      return if !@projekt_import.submitting?

      redirect_to adm_projekts_import_path(@projekt_import)
    end

    def overlay_params
      {
        "name" => params[:name].to_s.strip,
        "starts_at" => params[:starts_at].presence,
        "ends_at" => params[:ends_at].presence,
        "phase_names" => submitted_phase_names
      }
    end

    # The form posts one field per phase keyed by the source row id, which is
    # the handle the overlay and the copier's id map both use. The rest of the
    # entry (type, dates) is display context and passes through untouched.
    def submitted_phase_names
      submitted = params[:phase_names] || {}

      @projekt_import.overlay["phase_names"].to_a.map do |entry|
        name = submitted[entry["source_id"].to_s]

        entry.merge("name" => (name.presence || entry["name"]).to_s.strip)
      end
    end
end
