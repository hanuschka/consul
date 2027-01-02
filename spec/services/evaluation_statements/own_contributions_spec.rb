require "rails_helper"

describe EvaluationStatements::OwnContributions, :evaluation_statements do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let(:user) { create(:user) }
  let(:theme) { new_theme("Schatten") }
  let(:entries) { EvaluationStatements::OwnContributions.new(phase, user).entries }

  before do
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: false)
    Setting["ai.evaluation_statements"] = "active"
    phase.create_projekt_phase_evaluation_visibility!(show_themes: true)
  end

  def new_theme(title, **attributes)
    phase.evaluation_themes.create!(title: title, approved_at: 1.minute.from_now, **attributes)
  end

  def own_proposal(*labels, **attributes)
    read_proposal(phase, *labels, author: user, **attributes)
  end

  it "knows the contributions of one person only, the newest first" do
    old = own_proposal("Baum", theme: theme, created_at: 3.days.ago)
    recent = own_proposal("Bank", theme: theme, created_at: 1.day.ago)
    read_proposal(phase, "Dach", theme: theme)

    expect(entries.map(&:contribution)).to eq([recent, old])
  end

  it "counts a contribution in two languages once" do
    proposal = own_proposal("Baum", theme: theme)
    proposal.translations.create!(locale: "fr", title: "Arbre", description: "Plus d'ombre")

    expect(EvaluationStatements::OwnContributions.new(phase, user).count).to eq(1)
    expect(entries.size).to eq(1)
  end

  it "knows none for a guest or for nobody" do
    guest = create(:user, guest: true)
    read_proposal(phase, "Baum", theme: theme, author: guest)

    expect(EvaluationStatements::OwnContributions.new(phase, guest)).not_to be_any
    expect(EvaluationStatements::OwnContributions.new(phase, nil)).not_to be_any
  end

  it "leaves out what staff entered for somebody else" do
    own_proposal("Baum", theme: theme, on_behalf_of: "Maria Muster")
    mine = own_proposal("Bank", theme: theme, on_behalf_of: "")

    expect(entries.map(&:contribution)).to eq([mine])
  end

  it "leaves out what is hidden, withdrawn or not accepted" do
    own_proposal("Baum", theme: theme).hide
    own_proposal("Bank", theme: theme).update!(retired_at: Time.current, retired_reason: "done",
                                               retired_explanation: "Hat sich erledigt")
    own_proposal("Dach", theme: theme).update!(admin_accepted: false)

    expect(entries).to be_empty
  end

  it "names every public theme with the words that are in it" do
    proposal = own_proposal("Baum", description: "Mehr Bäume. Mehr Bänke. Mehr Licht.", theme: theme)
    source = EvaluationSource.find_by!(source: proposal)
    source.evaluation_statements.destroy_all
    { theme => 0..10, new_theme("Sitzen") => 12..22, new_theme("Abends") => 24..34 }.each do |record, range|
      source.evaluation_statements.create!(start_pos: range.begin, end_pos: range.end + 1, kind: :solution,
                                           label: record.title, evaluation_theme: record,
                                           assigned_at: Time.current)
    end

    expect(entries.sole.state).to eq(:complete)
    expect(entries.sole.themes.map { [it.title, it.passages.map(&:quote)] })
      .to eq([["Schatten", ["Mehr Bäume."]], ["Sitzen", ["Mehr Bänke."]], ["Abends", ["Mehr Licht."]]])
  end

  it "hands out an answer only once it is published" do
    own_proposal("Baum", theme: theme)
    theme.update!(response: "Wir pflanzen zwölf Bäume.")
    expect(entries.sole.themes.sole.response).to be_nil

    theme.publish_response!
    expect(EvaluationStatements::OwnContributions.new(phase, user).entries.sole.themes.sole.response)
      .to eq("Wir pflanzen zwölf Bäume.")
  end

  describe "the state of a contribution" do
    it "says when there is more than the public themes show" do
      proposal = own_proposal("Baum", theme: theme)
      EvaluationSource.find_by!(source: proposal).evaluation_statements
        .create!(start_pos: 0, end_pos: 4, kind: :problem, label: "Bank",
                 evaluation_theme: new_theme("Entwurf", approved_at: nil), assigned_at: Time.current)

      expect(entries.sole.state).to eq(:partly)
      expect(entries.sole.themes.map(&:title)).to eq(["Schatten"])
    end

    it "says that nothing is public yet, without naming a theme" do
      own_proposal("Baum", theme: new_theme("Entwurf", approved_at: nil))
      own_proposal("Bank")
      own_proposal("Dach", theme: theme)
      statement("Dach").update!(assigned_at: 1.hour.from_now)

      expect(entries.map(&:state)).to all eq(:not_public)
      expect(entries.flat_map(&:themes)).to be_empty
    end

    it "tells a contribution without a statement from one that was not read" do
      empty = own_proposal
      unread = create(:proposal, projekt_phase: phase, admin_accepted: true, author: user)
      failed = own_proposal("Baum")
      EvaluationSource.find_by!(source: failed).failed!

      expect(entries.to_h { [it.contribution, it.state] })
        .to eq(empty => :no_statement, unread => :unread, failed => :unread)
    end

    it "shows no passage of a text that was changed since" do
      own_proposal("Baum", theme: theme).update!(description: "Etwas ganz anderes")

      expect(entries.sole).to have_attributes(state: :edited, themes: [])
    end
  end

  it "reads comments and budget proposals as well" do
    comment_phase = create(:comment_phase, projekt: projekt, active: true)
    comment = create(:comment, commentable: comment_phase, user: user)
    create(:comment, commentable: comment_phase)
    budget_phase = create(:budget_phase, projekt: projekt, active: true)
    heading = create(:budget_heading, group: create(:budget_group, budget: budget_phase.reload.budget))
    investment = create(:budget_investment, heading: heading, author: user)
    create(:budget_investment, heading: heading)

    expect(EvaluationStatements::OwnContributions.new(comment_phase, user).entries.map(&:contribution))
      .to eq([comment])
    expect(EvaluationStatements::OwnContributions.new(budget_phase, user).entries.map(&:contribution))
      .to eq([investment])
  end

  describe ".all_of" do
    def phases
      EvaluationStatements::OwnContributions.all_of(user).map { it.projekt_phase.id }
    end

    it "lists the phases with public themes the person wrote something in" do
      own_proposal("Baum", theme: theme)
      other = create(:proposal_phase, projekt: projekt, active: true)
      other.create_projekt_phase_evaluation_visibility!(show_themes: true)
      read_proposal(other, "Bank", theme: other.evaluation_themes.create!(title: "Sitzen",
                                                                          approved_at: 1.minute.from_now))

      expect(phases).to eq([phase.id])
    end

    it "lists nothing visitors cannot see" do
      own_proposal("Baum", theme: theme)

      phase.projekt_phase_evaluation_visibility.update!(show_themes: false)
      expect(phases).to be_empty

      phase.projekt_phase_evaluation_visibility.update!(show_themes: true)
      phase.update!(active: false)
      expect(phases).to be_empty

      phase.update!(active: true)
      theme.withdraw_approval!
      expect(phases).to be_empty
    end

    it "lists nothing while the instance does not use the evaluation" do
      own_proposal("Baum", theme: theme)
      Setting["ai.evaluation_statements"] = ""

      expect(phases).to be_empty
    end
  end
end
