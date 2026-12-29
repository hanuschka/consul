# Starts a projekt from a template: first the choice, then the few answers the
# template asks for. The projekt itself is only created at the end of the review
# step, as with every other source.
class Adm::Projekts::Imports::FromTemplatesController < Adm::Projekts::BaseController
  before_action :authorize_create
  before_action :find_template

  def new
    @setup_form = ProjektTemplate::SetupForm.new(template: @template) if @template

    assign_breadcrumbs
  end

  def create
    if @template.blank?
      redirect_to new_adm_projekts_imports_from_template_path
      return
    end

    @setup_form = ProjektTemplate::SetupForm.from_params(@template, params)

    if !@setup_form.valid?
      assign_breadcrumbs

      render :new, status: :unprocessable_entity
      return
    end

    result = ProjektTemplates::StartImportService.call(user: current_user, form: @setup_form)

    redirect_to helpers.import_review_path(result.data[:projekt_import])
  end

  private

    def authorize_create
      authorize [:adm, :projekts, Projekt], :create?
    end

    # A link to a template that is no longer there leads to the choice.
    def find_template
      @template = ProjektTemplate.find(params[:template])
    end

    def assign_breadcrumbs
      @breadcrumbs = [
        { name: t("adm.projekts.home.title"), url: adm_projekts_root_path },
        { name: t("adm.projekts.imports.index.title"), url: adm_projekts_imports_path },
        { name: t("adm.projekts.templates.new.title") }
      ]
    end
end
