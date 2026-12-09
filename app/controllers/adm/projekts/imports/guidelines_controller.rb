class Adm::Projekts::Imports::GuidelinesController < Adm::Projekts::BaseController
  before_action :authorize_update

  def update
    max_length = ::ProjektImports::PlatformGuidelines::MAX_LENGTH

    if guidelines_text.length > max_length
      redirect_to(
        adm_projekts_imports_prompts_path,
        alert: t("adm.projekts.imports.guidelines.update.too_long", count: max_length)
      )
      return
    end

    ::ProjektImports::PlatformGuidelines.save(
      guidelines: guidelines_text,
      include_evaluation_context: guidelines_params[:include_evaluation_context] == "1"
    )

    redirect_to(
      adm_projekts_imports_prompts_path,
      notice: t("adm.projekts.imports.guidelines.update.success")
    )
  end

  private

    def authorize_update
      authorize(
        :projekt_import_guidelines,
        :update?,
        policy_class: Adm::Projekts::ProjektImportGuidelinesPolicy
      )
    end

    def guidelines_params
      params.require(:projekt_import_guidelines).permit(:guidelines, :include_evaluation_context)
    end

    def guidelines_text
      ::ProjektImports::PlatformGuidelines.normalize(guidelines_params[:guidelines])
    end
end
