module ProjektTemplateDrafts
  # An import from the template that ships with the application, as the setup
  # form leaves it behind.
  def template_import(user:, starts_on: "2027-03-01", ends_on: "2027-06-30",
placeholders: { "Gemeinde" => "Musterstadt" })
    form = ProjektTemplate::SetupForm.new(
      template: ProjektTemplate.find("kommunale_waermeplanung"),
      starts_on: starts_on, ends_on: ends_on, placeholders: placeholders
    )

    ProjektTemplates::StartImportService.call(user: user, form: form).data[:projekt_import]
  end
end

RSpec.configure do |config|
  config.include ProjektTemplateDrafts
end
