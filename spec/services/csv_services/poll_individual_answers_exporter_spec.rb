require "rails_helper"

describe CsvServices::PollIndividualAnswersExporter do
  let(:poll) { create(:poll) }
  let(:source) { create(:poll_question, poll: poll) }
  let(:bundle) { create(:poll_question, :bundle, poll: poll, contextualize_by_poll_question_id: source.id) }
  let!(:template) { create(:poll_question, :map_points, poll: poll, parent_question: bundle, given_order: 1) }

  before do
    create(:poll_question_answer, question: source, title: "Radwege")
    bundle.regenerate_contexted_clones
  end

  it "lists the pin coordinates of a map answer and names its measure" do
    map_question = template.contexted_variants.first
    answer = map_question.answers.new(author: create(:user))
    answer.save_and_record_voter_participation
    answer.map_points.create!(latitude: 51.52, longitude: 6.92)
    answer.map_points.create!(latitude: 51.53, longitude: 6.93)

    rows = CSV.parse(described_class.call(poll), col_sep: ";", headers: true)
    row = rows.find { |csv_row| csv_row["Frage"] == "#{map_question.title} (Radwege)" }

    expect(row["Antwort"]).to eq "51.52, 6.92; 51.53, 6.93"
  end

  describe "with an address grouping" do
    let(:zones) { RegisteredAddress::Grouping.create!(key: "Zone") }
    let(:question) { create(:poll_question, poll: poll, title: "Wohnort") }
    let(:option) { create(:poll_question_answer, question: question, title: "Stadt") }

    def resident_of(groupings)
      create(:user, registered_address: create(:registered_address, groupings: groupings))
    end

    def answer_as(user)
      question.answers.create!(author: user, question_answer: option)
    end

    def csv(**options)
      CsvServices::PollIndividualAnswersExporter.call(poll, **options)
    end

    def export(**options)
      CSV.parse(csv(**options), col_sep: ";", headers: true)
    end

    it "adds the value of the registered address of each respondent right after the pseudonym" do
      answer_as(resident_of("Zone" => "3"))
      answer_as(resident_of("Zone" => "7"))

      rows = export(address_grouping: zones)

      expect(rows.headers.first(3)).to eq %w[Teilnehmer Zone Frage]
      expect(rows.map { |row| [row["Teilnehmer"], row["Zone"]] }).to eq [%w[R001 3], %w[R002 7]]
    end

    it "leaves the cell empty for a respondent without a registered address or without a value" do
      answer_as(create(:user))
      answer_as(resident_of("Bezirk" => "Nord"))

      expect(export(address_grouping: zones).map { |row| row["Zone"] }).to all(be_blank)
    end

    it "exports only the chosen grouping" do
      answer_as(resident_of("Zone" => "3", "Blockseite" => "0815"))

      expect(csv(address_grouping: zones)).not_to include "Blockseite"
      expect(csv(address_grouping: zones)).not_to include "0815"
    end

    it "names the column after the grouping when that has a name" do
      zones.update!(name: "Parkzone")
      answer_as(resident_of("Zone" => "3"))

      rows = export(address_grouping: zones)

      expect(rows.headers).to include "Parkzone"
      expect(rows.headers).not_to include "Zone"
      expect(rows.first["Parkzone"]).to eq "3"
    end

    it "guards a value that starts like a spreadsheet formula" do
      answer_as(resident_of("Zone" => "=SUM(A1:A9)"))

      expect(export(address_grouping: zones).first["Zone"]).to eq "^SUM(A1:A9)"
    end

    it "keeps the columns as they are without a grouping" do
      answer_as(resident_of("Zone" => "3"))

      expect(export.headers).to eq ["Teilnehmer", "Frage", "Antwort", "Offene Antwort", "Gewicht",
                                    "Abgegeben am"]
    end
  end
end
