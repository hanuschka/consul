require "rails_helper"

describe DeficiencyReport::OfficialAnswerTemplate do
  def template(title)
    DeficiencyReport::OfficialAnswerTemplate.create!(title: title, text: "Wird bearbeitet.")
  end

  describe ".alphabetical" do
    it "orders by title, ignoring case and sorting umlauts with their base letter" do
      zaun = template("Zaun")
      ampel = template("ampel")
      aeste = template("Äste")

      expect(DeficiencyReport::OfficialAnswerTemplate.alphabetical).to eq [ampel, aeste, zaun]
    end

    it "keeps templates with the same title in the order they were created" do
      first = template("Weitergeleitet")
      second = template("weitergeleitet")

      expect(DeficiencyReport::OfficialAnswerTemplate.alphabetical).to eq [first, second]
    end
  end

  it "keeps the order of creation where no other order is asked for" do
    zaun = template("Zaun")
    ampel = template("ampel")

    expect(DeficiencyReport::OfficialAnswerTemplate.all).to eq [zaun, ampel]
  end
end
