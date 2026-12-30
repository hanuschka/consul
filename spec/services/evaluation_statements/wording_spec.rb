require "rails_helper"

describe EvaluationStatements::Wording do
  let(:texts) { ["Die Bänke am See sind seit Jahren kaputt und niemand kümmert sich."] }
  let(:wording) { EvaluationStatements::Wording.new(["Tempo 30 gewünscht", "Bänke kaputt"]) { texts } }

  it "drops a title that copies a contribution or invents a figure" do
    expect(wording.title("Bänke am See sind seit Jahren kaputt", max: 60)).to be_nil
    expect(wording.title("BÄNKE am See, sind seit Jahren kaputt!", max: 60)).to be_nil
    expect(wording.title("Bänke für 12 Personen", max: 60)).to be_nil
    expect(wording.title(" ", max: 60)).to be_nil
    expect(wording.title("Tempo 30 vor der Schule.", max: 60)).to eq("Tempo 30 vor der Schule")
  end

  it "drops only the sentences of a summary that are not its own" do
    expect(wording.summary("Viele wünschen sich Tempo 30 am Ort. Das sagen 14 Personen. " \
                           "Die Bänke am See sind seit Jahren kaputt. Es fehlt an Pflege."))
      .to eq("Viele wünschen sich Tempo 30 am Ort. Es fehlt an Pflege.")
    expect(wording.summary("Das sagen 14 Personen.")).to be_nil
  end

  it "removes personal data" do
    expect(wording.summary("Frau Musterfrau ist unter 0821 1234567 erreichbar."))
      .not_to match(/Musterfrau|0821/)
  end

  it "does not load the contributions for a wording too short to copy one" do
    wording = EvaluationStatements::Wording.new([]) { raise "loaded" }

    expect(wording.title("Bänke am See", max: 60)).to eq("Bänke am See")
  end
end
