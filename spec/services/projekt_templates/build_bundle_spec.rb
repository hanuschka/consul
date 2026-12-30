require "rails_helper"

describe ProjektTemplates::BuildBundle do
  let(:template) { ProjektTemplate.find("kommunale_waermeplanung") }
  let(:author) { create(:administrator).user }
  let(:state) do
    {
      "starts_on" => "2027-03-01",
      "ends_on" => "2027-06-30",
      "placeholders" => { "Gemeinde" => "Musterstadt", "Planungsbüro" => "Wärme & Co. <Büro>" }
    }
  end

  around { |example| I18n.with_locale(:de) { example.run } }

  def draft(changes = {})
    ProjektTemplate::Draft.new(template: template, state: state.merge(changes))
  end

  def build(changes = {})
    projekt = create(:projekt, author: author, activated: false)
    result = Projekts::CrossInstanceImport::ImportService.call(
      bundle: JSON.parse(draft(changes).bundle.to_json), target: projekt
    )
    raise result.error if !result.success?

    projekt.reload
  end

  def phase_of(projekt, type)
    projekt.projekt_phases.find_by(type: "ProjektPhase::#{type}")
  end

  def block_bodies(projekt)
    SiteCustomization::ContentBlock.where(projekt_id: projekt.id).order(:position).map(&:body)
  end

  it "builds the whole projekt, hidden and with the survey not live yet" do
    projekt = build

    expect(projekt).to have_attributes(
      name: "Kommunale Wärmeplanung Musterstadt", activated: false,
      total_duration_start: Date.new(2027, 3, 1), total_duration_end: Date.new(2027, 6, 30)
    )
    expect(projekt.page).to have_attributes(
      title: "Kommunale Wärmeplanung Musterstadt", subtitle: "Wie heizt Musterstadt in Zukunft?"
    )
    expect(projekt.projekt_phases.order(:given_order).map(&:phase_tab_name)).to eq [
      "Ablauf", "Umfrage", "Hinweise auf der Karte", "Termine", "Stellungnahme"
    ]
    expect(block_bodies(projekt).size).to eq 7

    poll = phase_of(projekt, "VotingPhase").polls.sole
    expect(poll).not_to be_live
    expect(poll.questions.where(parent_question_id: nil).count).to eq 13
    expect(poll.questions.where.not(parent_question_id: nil).count).to eq 6
    expect(phase_of(projekt, "FormularPhase").formular.formular_fields.count).to eq 6
    expect(phase_of(projekt, "MilestonePhase").milestones.count).to eq 5
    expect(phase_of(projekt, "EventPhase").projekt_events.sole.datetime.strftime("%H:%M")).to eq "18:30"
  end

  it "keeps every phase inside the period and gives the statement phase its month" do
    projekt = build

    projekt.projekt_phases.where.not(start_date: nil).find_each do |phase|
      expect(phase.start_date.to_date).to be >= Date.new(2027, 3, 1)
      expect(phase.end_date.to_date).to be <= Date.new(2027, 6, 30)
    end

    statement = phase_of(projekt, "FormularPhase")
    expect(statement.end_date.to_date).to be >= statement.start_date.to_date + 1.month
  end

  it "fills in the municipality everywhere and leaves no mark behind" do
    json = draft.bundle.to_json

    expect(json).to include "Musterstadt"
    expect(json).not_to include "[Gemeinde]"
    expect(json).not_to include "{{"
    expect(json).not_to include "data-template-phase"
  end

  it "escapes what the admin typed where the text is HTML" do
    projekt = build

    expect(phase_of(projekt, "EventPhase").projekt_events.sole.description)
      .to include "Wärme &amp; Co. &lt;Büro&gt;"
    expect(block_bodies(projekt).join).to include "Wärme &amp; Co. &lt;Büro&gt;"
  end

  it "points every button of the page at the phase of the new projekt" do
    projekt = build
    linked_ids = block_bodies(projekt).join.scan(/projekt_phase_id=(\d+)/).flatten.map(&:to_i).uniq

    expect(linked_ids).to match_array(
      %w[VotingPhase ProposalPhase EventPhase FormularPhase].map { |type| phase_of(projekt, type).id }
    )
  end

  it "leaves out a removed phase together with its buttons and sentences" do
    projekt = build("removed_phases" => ["survey"])

    expect(phase_of(projekt, "VotingPhase")).to be_nil
    expect(block_bodies(projekt).join).not_to include "Umfrage"
    expect(phase_of(projekt, "MilestonePhase").milestones.map(&:description).join).not_to include "Umfrage"
  end

  it "leaves out removed questions and counts the parts of the survey anew" do
    poll = phase_of(
      build("removed_questions" => ["survey.q1", "survey.q2", "survey.q3", "survey.q4", "survey.q5",
"survey.q9.i2"]),
      "VotingPhase"
    ).polls.sole
    questions = poll.questions.where(parent_question_id: nil).order(:given_order)

    expect(questions.size).to eq 8
    expect(questions.first.title).to eq "Wie alt ist die Heizung?"
    expect(questions.first.intro).to include "Teil 1 von 2: So heizen Sie heute"
    expect(poll.questions.where.not(parent_question_id: nil).count).to eq 5
  end

  it "keeps the confirmation mail and the choices of the form" do
    fields = phase_of(build, "FormularPhase").formular.formular_fields
    email = fields.find_by(kind: "email")

    expect(email.options).to include(
      "email_for_confirmation" => "1",
      "email_for_confirmation_subject" => "Ihre Stellungnahme zum Wärmeplan Musterstadt"
    )
    expect(email.options["validates"]).to be_present
    expect(fields.find_by(kind: "dropdown").choices.size).to eq 3
  end

  it "builds two projekts from one template that do not affect each other" do
    first = build
    second = build("placeholders" => { "Gemeinde" => "Beispielheim" })
    phase_of(second, "VotingPhase").polls.sole.questions.first.update!(title: "Geändert, nur hier")

    expect(second.name).to eq "Kommunale Wärmeplanung Beispielheim"
    expect(first.reload.name).to eq "Kommunale Wärmeplanung Musterstadt"
    expect(phase_of(first, "VotingPhase").polls.sole.questions.ids)
      .not_to include(*phase_of(second, "VotingPhase").polls.sole.questions.ids)
  end

  it "lists the placeholders nobody has filled in" do
    expect(draft.open_placeholders).to include "Zieljahr", "Ortsteil 1", "Ort der Veranstaltung"
    expect(draft.open_placeholders).not_to include "Gemeinde", "Planungsbüro"
  end
end
