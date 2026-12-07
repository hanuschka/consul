require "rails_helper"

describe ProjektImports::PlatformGuidelines do
  before do
    set_setting(Ai::EvaluationContext::SETTING_KEY, "Musterstadt, 48.000 Einwohner")
  end

  it "reads the guidelines saved in /adm" do
    ProjektImports::PlatformGuidelines.save(
      guidelines: "  Sprich die Bürgerinnen und Bürger mit „Sie“ an.  ",
      include_evaluation_context: false
    )
    Current.settings = nil

    guidelines = ProjektImports::PlatformGuidelines.current

    expect(guidelines.guidelines).to eq "Sprich die Bürgerinnen und Bürger mit „Sie“ an."
    expect(guidelines.municipality_context).to be nil
  end

  it "has nothing to add when the field is empty" do
    ProjektImports::PlatformGuidelines.save(guidelines: "", include_evaluation_context: false)
    Current.settings = nil

    guidelines = ProjektImports::PlatformGuidelines.current

    expect(guidelines.guidelines).to be nil
    expect(guidelines.municipality_context).to be nil
  end

  it "hands over the global AI context only when the checkbox is set" do
    ProjektImports::PlatformGuidelines.save(guidelines: "", include_evaluation_context: true)
    Current.settings = nil

    expect(ProjektImports::PlatformGuidelines.current.municipality_context)
      .to eq "Musterstadt, 48.000 Einwohner"
  end
end
