require "rails_helper"

describe ProjektImportPrompt do
  def build_prompt(name: "Jugendbeteiligung", body: "Sprich Jugendliche mit „du“ an.")
    ProjektImportPrompt.new(name: name, body: body)
  end

  it "is valid with a name and an instruction" do
    expect(build_prompt).to be_valid
  end

  it "needs a name and an instruction" do
    expect(build_prompt(name: "")).not_to be_valid
    expect(build_prompt(body: "")).not_to be_valid
  end

  it "keeps names unique regardless of case" do
    build_prompt.save!

    duplicate = build_prompt(name: "jugendbeteiligung")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:name]).to be_present
  end

  it "trims the name, so a trailing space does not make a second prompt" do
    build_prompt.save!

    duplicate = build_prompt(name: "Jugendbeteiligung ")

    expect(duplicate.name).to eq "Jugendbeteiligung"
    expect(duplicate).not_to be_valid
  end

  it "stores submitted line breaks as one character" do
    prompt = build_prompt(body: "Erste Zeile\r\nZweite Zeile")

    expect(prompt.body).to eq "Erste Zeile\nZweite Zeile"
  end

  it "lists prompts by name regardless of case" do
    ProjektImportPrompt.create!(name: "jugendbeteiligung", body: "a")
    ProjektImportPrompt.create!(name: "Barrierefreies Beteiligungsprojekt", body: "b")

    expect(ProjektImportPrompt.ordered.map(&:name))
      .to eq ["Barrierefreies Beteiligungsprojekt", "jugendbeteiligung"]
  end
end
