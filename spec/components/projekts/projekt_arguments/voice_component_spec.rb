require "rails_helper"

describe Projekts::ProjektArguments::VoiceComponent, type: :component do
  let(:phase) { create(:notification_argument_phase, projekt: create(:projekt)) }
  let(:voice) do
    phase.projekt_arguments.create!(name: "Miriam Okafor", pro: true, position: "Anwohnerin",
                                    note: "Der Platz ist ruhiger.")
  end

  def attach_image(credits)
    image = voice.build_image(user: create(:user), credits: credits)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
  end

  it "names the credit of the picture below the person" do
    attach_image("©Stadt Musterhausen")

    render_inline(Projekts::ProjektArguments::VoiceComponent.new(voice: voice))

    expect(page).to have_css(".dt-voice--person .dt-voice--credit", count: 1, text: "©Stadt Musterhausen")
  end

  it "has no line for the credit where none is given" do
    attach_image(nil)

    render_inline(Projekts::ProjektArguments::VoiceComponent.new(voice: voice))

    expect(page).to have_css(".dt-voice--avatar img")
    expect(page).not_to have_css(".dt-voice--credit")
  end
end
