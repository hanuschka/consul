# The full list of a finished import's warnings, for the review path. The
# warnings reach the created projekt as a flash; when the list is too long for
# the session cookie, the flash points here instead, since the review form a
# finished import would otherwise reopen only redirects to the projekt.
class Adm::Projekts::Imports::WarningsController < Adm::Projekts::BaseController
  include Adm::Projekts::ProjektImportScoped

  before_action :authorize_create
  before_action :find_projekt_import
  before_action :ensure_completed_import!

  def show
    @warning_messages = helpers.import_warning_messages(@projekt_import)

    @breadcrumbs = [
      { name: t("adm.projekts.home.title"), url: adm_projekts_root_path },
      { name: t("adm.projekts.imports.index.title"), url: adm_projekts_imports_path },
      { name: t("adm.projekts.imports.warnings_page.title") }
    ]
  end

  private

    def authorize_create
      authorize [:adm, :projekts, Projekt], :create?
    end

    def find_projekt_import
      @projekt_import = visible_projekt_imports.find(params[:import_id])
    end

    def ensure_completed_import!
      if @projekt_import.completed? && @projekt_import.projekt_id.present?
        return
      end

      redirect_to adm_projekts_import_path(@projekt_import)
    end
end
