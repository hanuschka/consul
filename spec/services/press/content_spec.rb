require "rails_helper"
require "mitmachbox/error"

# The numbers and texts behind the „Presse & Veröffentlichung“ tab: prefilled
# from the stored project evaluation (never recomputed) and, for Mitmachbox
# phases, from the platform's approved key figures. Saved content wins.
describe Press::Content do
  let(:projekt) { create(:projekt) }
  let(:evaluation_status) { :completed }
  let(:total_participants) { 3 }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: evaluation_status, generated_at: Time.current,
      data: { "totals" => { "total_participants" => total_participants } }
    )
  end

  let(:reports_resource) { instance_double(Mitmachbox::Resources::Reports, find: platform_report) }
  let(:client) { instance_double(Mitmachbox::Client, reports: reports_resource) }
  let(:platform_report) { { "insights" => { "status" => "none" } } }
  let(:approved_report) do
    { "insights" => { "status" => "approved",
                      "content" => { "headline" => [{ "value" => "412", "label" => "Teilnahmen" },
                                                    { "value" => "73 %", "label" => "wollen mehr Schatten" }] } } }
  end

  subject(:content) { described_class.new(projekt) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  around { |example| I18n.with_locale(:de) { example.run } }

  VOTING = %i[projekt_phase voting_phase].freeze

  def add_phase(factory, order, stats = {}, attributes = {})
    phase = create(*Array(factory), { projekt: projekt, active: true, given_order: order, phase_tab_name: "Phase #{order}",
                              start_date: Date.new(2026, 3, order), end_date: Date.new(2026, 4, order) }.merge(attributes))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => stats.stringify_keys }
    )
    phase
  end

  describe "evaluable phases" do
    it "lists active phases of a supported type with a phase evaluation, ordered by given_order" do
      second = add_phase(:proposal_phase, 2, proposals_count: 5)
      first = add_phase(:budget_phase, 1, investments_count: 8)
      add_phase(:proposal_phase, 3, { proposals_count: 1 }, active: false)
      create(:proposal_phase, projekt: projekt, active: true, given_order: 4)
      other_type = add_phase(:point_of_interest_phase, 5, {})

      expect(content.selectable_phases).to eq([first, second])
      expect(content.selectable_phases).not_to include(other_type)
    end

    it "is empty without a completed evaluation" do
      projekt.projekt_evaluation.update!(status: :processing)
      add_phase(:proposal_phase, 1, proposals_count: 5)

      expect(described_class.new(projekt).selectable_phases).to eq([])
      expect(described_class.new(projekt).evaluation_ready?).to be(false)
    end

    it "is empty for a projekt without any evaluation" do
      other = described_class.new(create(:projekt))

      expect(other.selectable_phases).to eq([])
      expect(other.evaluation_ready?).to be(false)
      expect(other.participants_total).to eq(0)
    end
  end

  describe "#evaluation_ready?" do
    it "needs a completed evaluation with an evaluable phase" do
      expect(content.evaluation_ready?).to be(false)

      add_phase(:proposal_phase, 1, proposals_count: 5)

      expect(described_class.new(projekt).evaluation_ready?).to be(true)
    end
  end

  describe "#selected_phases" do
    let!(:first) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:second) { add_phase(VOTING, 2, participants_count: 9) }

    it "is every evaluable phase while nothing is stored" do
      expect(content.selected_phases.map(&:id)).to eq([first.id, second.id])
    end

    it "follows the stored selection in phase order" do
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [second.id])

      expect(described_class.new(projekt).selected_phases.map(&:id)).to eq([second.id])
    end

    it "drops a phase that was deactivated or deleted since" do
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [first.id, second.id, 0])
      first.update!(active: false)

      expect(described_class.new(projekt).selected_phases.map(&:id)).to eq([second.id])

      second.destroy!

      expect(described_class.new(projekt).selected_phases).to eq([])
    end
  end

  describe "#select_phases!" do
    let!(:first) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:second) { add_phase(VOTING, 2, participants_count: 9) }

    it "stores the ids in phase order" do
      content.select_phases!([second.id.to_s, first.id])

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([first.id, second.id])
    end

    it "drops ids outside the selectable phases" do
      foreign = create(:proposal_phase, projekt: create(:projekt), active: true)

      content.select_phases!([second.id, foreign.id, 0])

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([second.id])
      expect(content.selected_phases.map(&:id)).to eq([second.id])
    end

    it "refuses an empty list" do
      expect { content.select_phases!([]) }.to raise_error(described_class::EmptySelection)
      expect { content.select_phases!(nil) }.to raise_error(described_class::EmptySelection)
    end

    it "refuses a list without a single selectable phase and keeps the old selection" do
      content.select_phases!([first.id])

      expect { content.select_phases!([0]) }.to raise_error(described_class::EmptySelection)
      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([first.id])
    end
  end

  describe "#participants_total" do
    it "reads the stored project total" do
      expect(content.participants_total).to eq(3)
    end

    context "with a string total" do
      let(:total_participants) { "12" }

      it "is an integer" do
        expect(content.participants_total).to eq(12)
      end
    end
  end

  describe "#period" do
    it "spans the selected phases" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      add_phase(VOTING, 3, participants_count: 9)

      expect(content.period).to eq([Date.new(2026, 3, 1), Date.new(2026, 4, 3)])
    end

    it "is nil without selected phases or without dates" do
      expect(content.period).to be_nil

      add_phase(:proposal_phase, 1, { proposals_count: 5 }, start_date: nil, end_date: nil)

      expect(described_class.new(projekt).period).to be_nil
    end
  end

  describe "#values" do
    context "without a completed evaluation" do
      let(:evaluation_status) { :processing }

      it "is the empty skeleton" do
        add_phase(:proposal_phase, 1, proposals_count: 5)

        expect(described_class.new(projekt).values).to eq(
          "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => ""
        )
        expect(described_class.new(projekt).saved?).to be(false)
      end
    end

    context "with a completed evaluation" do
      before do
        add_phase(:proposal_phase, 1, proposals_count: 5)
        add_phase(VOTING, 2, participants_count: 9)
      end

      it "prefills headline, Dank, one figure per phase and an empty next-steps text" do
        values = described_class.new(projekt).values

        expect(values).to eq(
          "headline" => "Das haben Sie gesagt",
          "dank" => "Danke! 3 Menschen haben mitgemacht.",
          "kennzahlen" => [{ "value" => "5", "label" => "Vorschläge" }, { "value" => "9", "label" => "Teilnehmende" }],
          "naechste_schritte" => ""
        )
        expect(described_class.new(projekt).saved?).to be(false)
      end

      context "with a single participant" do
        let(:total_participants) { 1 }

        it "uses the singular" do
          expect(described_class.new(projekt).values["dank"]).to eq("Danke! 1 Mensch hat mitgemacht.")
        end
      end

      context "without participants" do
        let(:total_participants) { 0 }

        it "leaves the Dank empty" do
          expect(described_class.new(projekt).values["dank"]).to eq("")
        end
      end

      it "reads only the stored evaluation, never the live statistics" do
        allow(ProjektEvaluations::AggregateStatistics).to receive(:call)
        allow(ProjektEvaluations::AggregateStatistics).to receive(:new)

        described_class.new(projekt).values

        expect(ProjektEvaluations::AggregateStatistics).not_to have_received(:call)
        expect(ProjektEvaluations::AggregateStatistics).not_to have_received(:new)
      end

      it "returns saved content instead of the prefill" do
        described_class.new(projekt).save!(
          "headline" => "Eigene Zeile", "dank" => "", "kennzahlen" => [{ "value" => "1", "label" => "Eins" }],
          "naechste_schritte" => "Im Herbst"
        )

        fresh = described_class.new(projekt)

        expect(fresh.saved?).to be(true)
        expect(fresh.values).to eq(
          "headline" => "Eigene Zeile", "dank" => "", "kennzahlen" => [{ "value" => "1", "label" => "Eins" }],
          "naechste_schritte" => "Im Herbst"
        )
      end

      it "returns saved content even when the evaluation is not ready any more" do
        described_class.new(projekt).save!("headline" => "Eigene Zeile")
        evaluation.update!(status: :processing)

        expect(described_class.new(projekt).values).to include("headline" => "Eigene Zeile", "kennzahlen" => [])
      end
    end

    it "follows the phase selection" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      voting = add_phase(VOTING, 2, participants_count: 9)
      described_class.new(projekt).select_phases!([voting.id])

      expect(described_class.new(projekt).values["kennzahlen"]).to eq([{ "value" => "9", "label" => "Teilnehmende" }])
    end

    it "keeps at most four figures" do
      add_phase(:proposal_phase, 1, proposals_count: 1)
      add_phase(VOTING, 2, participants_count: 2)
      add_phase(:budget_phase, 3, investments_count: 3)
      add_phase(:projekt_phase, 4, { comments_count: 4 }, type: "ProjektPhase::CommentPhase")
      add_phase(:proposal_phase, 5, proposals_count: 5)

      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"].size).to eq(4)
      expect(fresh.figure_options.size).to eq(5)
    end
  end

  describe "Mitmachbox phases" do
    let(:platform_report) { approved_report }
    let!(:proposal) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:mitmachbox) { add_phase(:mitmachbox_phase, 2, responses_total: 40) }

    it "adds the platform's approved headline figures after the phase's own figure" do
      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"]).to eq(
        [{ "value" => "5", "label" => "Vorschläge" }, { "value" => "40", "label" => "Antworten" },
         { "value" => "412", "label" => "Teilnahmen" }, { "value" => "73 %", "label" => "wollen mehr Schatten" }]
      )
      expect(reports_resource).to have_received(:find).with(mitmachbox.mitmachbox_survey_id)
    end

    it "lists every option with its phase title" do
      options = described_class.new(projekt).figure_options

      expect(options).to include(
        { "value" => "5", "label" => "Vorschläge", "phase_title" => "Phase 1" },
        { "value" => "412", "label" => "Teilnahmen", "phase_title" => "Phase 2" }
      )
      expect(options.size).to eq(4)
    end

    it "reads the platform once per instance" do
      fresh = described_class.new(projekt)

      fresh.values
      fresh.figure_options

      expect(reports_resource).to have_received(:find).once
    end

    context "when the figures are not approved" do
      let(:platform_report) do
        { "insights" => { "status" => "draft", "content" => { "headline" => [{ "value" => "1", "label" => "Entwurf" }] } } }
      end

      it "leaves them out" do
        labels = described_class.new(projekt).figure_options.map { |option| option["label"] }

        expect(labels).to eq(%w[Vorschläge Antworten])
      end
    end

    context "when the platform answers with something unexpected" do
      let(:platform_report) { { "insights" => { "status" => "approved", "content" => { "headline" => ["x", { "value" => nil, "label" => nil }] } } } }

      it "leaves the figures out without raising" do
        expect(described_class.new(projekt).figure_options.size).to eq(2)
      end
    end

    it "cuts platform figures to the limits" do
      long = { "insights" => { "status" => "approved", "content" => { "headline" => [{ "value" => "1" * 12, "label" => "b" * 80 }] } } }
      allow(reports_resource).to receive(:find).and_return(long)

      option = described_class.new(projekt).figure_options.last

      expect(option["value"].size).to eq(10)
      expect(option["label"].size).to eq(70)
    end

    it "keeps the other figures when the platform does not answer" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::Error)

      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"].map { |figure| figure["label"] }).to eq(%w[Vorschläge Antworten])
      expect(fresh.figure_options.size).to eq(2)
    end

    it "does not call the platform when it is not configured" do
      allow(Mitmachbox).to receive(:configured?).and_return(false)

      described_class.new(projekt).values

      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "does not call the platform for a phase without a survey" do
      mitmachbox.update_column(:mitmachbox_survey_id, nil)

      described_class.new(projekt).values

      expect(reports_resource).not_to have_received(:find)
    end

    it "does not call the platform for an unselected Mitmachbox phase" do
      described_class.new(projekt).select_phases!([proposal.id])

      described_class.new(projekt).values

      expect(reports_resource).not_to have_received(:find)
    end

    it "builds the client for the acting user" do
      user = create(:user)

      described_class.new(projekt, acting_user: user).values

      expect(Mitmachbox::Client).to have_received(:new).with(acting_user: user)
    end
  end

  describe "#save!" do
    before { add_phase(:proposal_phase, 1, proposals_count: 5) }

    it "raises RecordInvalid with a German message for a text over its limit" do
      expect { content.save!("headline" => "a" * 41) }.to raise_error(ActiveRecord::RecordInvalid, /Überschrift/)
    end

    it "raises RecordInvalid for more than four figures" do
      figures = Array.new(5) { |index| { "value" => index.to_s, "label" => "Zahl" } }

      expect { content.save!("kennzahlen" => figures) }.to raise_error(ActiveRecord::RecordInvalid, /Kennzahlen/)
    end

    it "does not store anything when it raises" do
      expect { content.save!("headline" => "a" * 41) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(ProjektPressSetting.count).to eq(0)
      expect(described_class.new(projekt).saved?).to be(false)
    end

    it "keeps a stored phase selection when the content is saved" do
      phase_id = content.selectable_phases.first.id
      content.select_phases!([phase_id])

      described_class.new(projekt).save!("headline" => "Titel")

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([phase_id])
    end
  end
end
