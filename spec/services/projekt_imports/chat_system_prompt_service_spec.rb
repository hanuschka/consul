require "rails_helper"

describe ProjektImports::ChatSystemPromptService do
  let(:projekt_import) do
    create(
      :projekt_import,
      ai_result: { "title" => "Spielplatz am See", "phases" => [] },
      additional_user_instructions: "Sprich Jugendliche mit „du“ an."
    )
  end

  def prompt
    ProjektImports::ChatSystemPromptService.call(projekt_import: projekt_import).data[:prompt]
  end

  it "carries the per-import instructions into every chat message" do
    expect(prompt).to include "## Instructions from the administrator\n\nSprich Jugendliche mit „du“ an."
    expect(prompt).not_to include "## Platform guidelines for imported projects"
  end

  it "carries the platform guidelines next to them, the per-import instructions winning" do
    set_setting(
      ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY,
      "Sprich die Bürgerinnen und Bürger mit „Sie“ an."
    )

    expect(prompt).to include "## Platform guidelines for imported projects"
    expect(prompt).to include "Sprich die Bürgerinnen und Bürger mit „Sie“ an."
    expect(prompt).to include "take precedence over the platform guidelines"
  end

  it "reads the guidelines anew, so an edit reaches a running chat" do
    first_prompt = prompt

    set_setting(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY, "Nenne immer eine Ansprechperson.")

    expect(first_prompt).not_to include "Nenne immer eine Ansprechperson."
    expect(prompt).to include "Nenne immer eine Ansprechperson."
  end
end
