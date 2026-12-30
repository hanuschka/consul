# Page numbers below the lists of the public pages (decided 06.12.2026, galerie/seitenzahlen):
# "Zurück" at the left, "Weiter" at the right, the page numbers in between; on a phone one row
# "Zurück · Seite 5 von 12 · Weiter". The markup is the Kaminari theme "dt"
# (app/views/custom/kaminari/dt). The administration areas keep the regular templates of
# app/views/kaminari, as do callers that name a theme of their own.
module DtPaginationHelper
  BACKEND_CONTROLLER_PATHS = %w[
    adm admin ckeditor dashboard deficiency_report_management file_manager idea_management
    management moderation officing projekt_management sdg_management valuation
  ].freeze

  def paginate(scope, **options)
    options[:theme] ||= "dt" if dt_pagination?

    super
  end

  def dt_pagination?
    Setting.new_design_enabled? && BACKEND_CONTROLLER_PATHS.exclude?(controller_path.split("/").first)
  end
end
