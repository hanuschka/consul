# Builds the projekt once the admin has confirmed it. Until then a template only
# leaves an import behind, so closing the page creates nothing.
class ProjektTemplates::CreateProjektService < ApplicationService
  def initialize(projekt_import:)
    @projekt_import = projekt_import
  end

  def call
    draft = projekt_import.template_draft
    projekt = Projekt.create!(
      name: draft.name, author: projekt_import.user, parent_id: nil, activated: false
    )
    projekt_import.record_created_projekt!(projekt)

    result = ::Projekts::CrossInstanceImport::ImportService.call(
      bundle: draft.bundle.deep_stringify_keys, target: projekt
    )
    return failure(result, projekt) if !result.success?

    ServiceResult.success(projekt: projekt, open_placeholders: draft.open_placeholders)
  end

  private

    attr_reader :projekt_import

    # The projekt is kept, as after a failed copy: the failure points at it.
    def failure(result, projekt)
      ServiceResult.failure(
        error: I18n.t("adm.projekts.templates.errors.create_failed"),
        error_details: (result.error_details || {}).merge(
          "message" => result.error, "created_projekt_id" => projekt.id
        )
      )
    end
end
