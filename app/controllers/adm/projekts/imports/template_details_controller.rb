# The answers a template was started with, open for correction for as long as the
# projekt has not been created.
class Adm::Projekts::Imports::TemplateDetailsController < Adm::Projekts::BaseController
  include Adm::Projekts::ProjektImportScoped

  before_action :authorize_create
  before_action :find_projekt_import
  before_action :ensure_open_draft

  def edit
    @setup_form = ProjektTemplate::SetupForm.from_draft(@projekt_import.template_draft)

    assign_breadcrumbs
  end

  def update
    @setup_form = ProjektTemplate::SetupForm.from_params(@projekt_import.template_draft.template, params)

    if !@setup_form.valid?
      assign_breadcrumbs

      render :edit, status: :unprocessable_entity
      return
    end

    ProjektTemplates::DraftEditor.new(projekt_import: @projekt_import).update_details(
      starts_on: @setup_form.starts_on,
      ends_on: @setup_form.ends_on,
      placeholders: @setup_form.placeholders
    )

    redirect_to helpers.import_review_path(@projekt_import), notice: t("adm.projekts.templates.details.saved")
  end

  private

    def authorize_create
      authorize [:adm, :projekts, Projekt], :create?
    end

    def find_projekt_import
      @projekt_import = visible_projekt_imports.from_template.find(params[:import_id])
    end

    def ensure_open_draft
      return if @projekt_import.chatting?

      redirect_to adm_projekts_import_path(@projekt_import)
    end

    def assign_breadcrumbs
      @breadcrumbs = [
        { name: t("adm.projekts.home.title"), url: adm_projekts_root_path },
        { name: t("adm.projekts.imports.index.title"), url: adm_projekts_imports_path },
        { name: t("adm.projekts.templates.details.title") }
      ]
    end
end
