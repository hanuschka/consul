require "rails_helper"

describe CsvServices::PollAnswersVotesExporter do
  let(:poll) { create(:voting_phase).poll }
  let(:participants) { create_list(:user, 10) }

  before { participants.each { |user| Poll::Voter.create!(poll: poll, user: user, origin: "web") } }

  def vote(question, answer, user)
    Poll::Answer.create!(question: question, question_answer: answer, author: user, answer: answer.title)
  end

  def rows
    CSV.parse(described_class.new(poll).call, col_sep: ";")
  end

  def row_for(title)
    rows.find { |row| row.first == title }
  end

  def public_percentages(question)
    phase_data = ProjektEvaluations::AggregateStatistics.new(poll.projekt_phase.projekt).call_for_phase(poll.projekt_phase)
    question_data = phase_data[:stats][:polls].first[:questions].find { |data| data[:id] == question.id }
    question_data[:answers].to_h { |answer| [answer[:title], answer[:percentage]] }
  end

  def csv_percentage(title)
    row_for(title)[2].delete("%").tr(",", ".").to_f
  end

  it "states the total number of poll participants first" do
    create(:poll_question, poll: poll)

    expect(rows.first).to eq ["Teilnehmende insgesamt", "10"]
  end

  context "with a single choice question answered by part of the participants" do
    let(:question) { create(:poll_question, poll: poll, title: "Mehr Bäume?") }
    let!(:yes) { create(:poll_question_answer, question: question, title: "Ja") }
    let!(:no) { create(:poll_question_answer, question: question, title: "Nein") }

    before do
      participants.first(3).each { |user| vote(question, yes, user) }
      participants[3, 3].each { |user| vote(question, no, user) }
    end

    it "shows the share of all poll participants, as the public results page does" do
      expect(row_for("Ja")).to eq ["Ja", "3", "30%"]
      expect(csv_percentage("Ja")).to eq public_percentages(question)["Ja"]
    end

    it "names how many people answered the question" do
      expect(rows).to include ["Mehr Bäume? (Antwortende: 6)", "Stimmenanzahl", "%"]
    end
  end

  context "with a multiple choice question" do
    let(:question) do
      create(:poll_question, poll: poll, title: "Welche Angebote?",
                             votation_type: VotationType.new(vote_type: :multiple, max_votes: 3))
    end
    let!(:answers) { %w[Spielplatz Bank Brunnen].map { |title| create(:poll_question_answer, question: question, title: title) } }

    before do
      participants.first(4).each { |user| vote(question, answers[0], user) }
      participants.first(2).each { |user| vote(question, answers[1], user) }
      participants.first(1).each { |user| vote(question, answers[2], user) }
    end

    it "matches the public results page for every answer" do
      public_values = public_percentages(question)

      %w[Spielplatz Bank Brunnen].each do |title|
        expect(csv_percentage(title)).to eq public_values[title]
      end
      expect(row_for("Spielplatz")).to eq ["Spielplatz", "4", "40%"]
      expect(rows).to include ["Welche Angebote? (Antwortende: 4)", "Stimmenanzahl", "%"]
    end
  end
end
