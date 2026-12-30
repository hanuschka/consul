require "rails_helper"

describe "Corrections of statements", type: :request do
  include_context "statements pages"

  let!(:theme) { new_theme("Schatten") }
  let!(:other) { new_theme("Wege") }

  def move(target, *labels)
    post move_adm_projekts_phase_statements_path(phase),
         params: { target: target, statement_ids: labels.map { statement(it).id }}
  end

  def edit_path(label)
    edit_adm_projekts_phase_statement_path(phase, statement(label))
  end

  def correct(label, **attributes)
    patch adm_projekts_phase_statement_path(phase, statement(label)), params: { statement: attributes }
  end

  it "warns before a passage that visitors see is changed" do
    read_proposal(phase, "Eins", theme: theme)
    phase.create_projekt_phase_evaluation_visibility!(show_themes: true)
    hint = "Eine geänderte Textstelle ist mit dem Speichern sofort öffentlich."
    expect(page(edit_path("Eins"))).to have_no_text(hint)

    theme.update!(approved_at: 1.minute.from_now)
    expect(page(edit_path("Eins"))).to have_text(hint)

    statement("Eins").update!(assigned_at: 1.hour.from_now)
    expect(page(edit_path("Eins"))).to have_no_text(hint)
  end

  describe "several at once" do
    before { read_proposal(phase, "Eins", "Zwei", "Drei", theme: theme) }

    it "moves them and marks them as corrected" do
      move(other.id, "Eins", "Zwei")

      expect(other.evaluation_statements.map(&:label)).to contain_exactly("Eins", "Zwei")
      expect(statement("Eins")).to have_attributes(edited_at: be_present)
      expect(statement("Drei")).to have_attributes(evaluation_theme: theme, edited_at: nil)
      expect(flash[:notice]).to eq("2 Aussagen sind geändert.")
    end

    it "takes them out of their theme for good" do
      move("none", "Eins")

      expect(statement("Eins")).to have_attributes(evaluation_theme_id: nil, assigned_at: be_present)
      expect(EvaluationStatement.ungrouped).to be_empty
    end

    it "discards them and brings them back into their theme" do
      move("dismiss", "Eins")
      expect(statement("Eins").dismissed_at).to be_present

      move("restore", "Eins")
      expect(statement("Eins")).to have_attributes(dismissed_at: nil, evaluation_theme: theme)
    end

    it "asks for a choice instead of guessing" do
      move(other.id)
      expect(flash[:alert]).to start_with("Bitte wählen Sie Aussagen aus")
      move("", "Eins")
      expect(flash[:alert]).to start_with("Bitte wählen Sie Aussagen aus")
      move("alles", "Eins")
      expect(theme.evaluation_statements.count).to eq(3)
    end

    it "touches neither statements nor themes of another phase" do
      foreign_phase = create(:proposal_phase, active: true)
      foreign_theme = new_theme("Fremd", projekt_phase: foreign_phase)
      read_proposal(foreign_phase, "Fremde Aussage", theme: foreign_theme)

      move(theme.id, "Fremde Aussage")
      move(foreign_theme.id, "Eins")

      expect(statement("Fremde Aussage").evaluation_theme).to eq(foreign_theme)
      expect(statement("Eins").evaluation_theme).to eq(theme)
    end

    it "changes nothing while a run is going on" do
      phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: Time.current)

      move("dismiss", "Eins")

      expect(statement("Eins").dismissed_at).to be_nil
    end
  end

  describe "a single one" do
    let(:text) { "Es ist heiß. Pflanzt Bäume! Danke." }

    before { read_proposal(phase, "Bäume", theme: theme, description: text) }

    it "offers every sentence and what is set now" do
      html = page(edit_path("Bäume"))

      expect(html).to have_select(
        "Erster Satz der Stelle",
        selected: "1: Es ist heiß.", options: ["1: Es ist heiß.", "2: Pflanzt Bäume!", "3: Danke."]
      )
      expect(html).to have_select("Letzter Satz der Stelle", selected: "3: Danke.")
      expect(html).to have_select("Thema", selected: "Schatten", options: ["Kein Thema", "Schatten", "Wege"])
      expect(html).to have_select("Art", selected: "Problem")
    end

    it "changes theme, kind, summary and passage" do
      correct("Bäume", theme_id: other.id, kind: "solution", label: "Bäume pflanzen",
                       first_sentence: 2, last_sentence: 2)

      changed = statement("Bäume pflanzen")
      expect(changed).to have_attributes(evaluation_theme: other, kind: "solution", edited_at: be_present)
      expect(text[changed.start_pos...changed.end_pos]).to eq("Pflanzt Bäume!")
    end

    it "is not a correction when nothing was changed" do
      correct("Bäume", theme_id: theme.id, kind: "problem", label: "Bäume",
                       first_sentence: 1, last_sentence: 3)

      expect(statement("Bäume").edited_at).to be_nil
    end

    it "refuses a passage that ends before it begins, unknown kinds and foreign themes" do
      foreign = new_theme("Fremd", projekt_phase: create(:proposal_phase, active: true))

      correct("Bäume", first_sentence: 3, last_sentence: 1)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(html).to have_css(".kern-error", text: "liegt vor dem ersten Satz")

      [{ last_sentence: 9 }, { kind: "anger" }, { theme_id: foreign.id }, { label: "" },
       { label: "x" * 81 }].each do |wrong|
        correct("Bäume", **wrong)
        expect(response).to have_http_status(:unprocessable_entity)
      end
      expect(statement("Bäume")).to have_attributes(edited_at: nil, evaluation_theme: theme)
    end

    it "says so when the contribution was edited in the meantime" do
      Proposal.last.update!(description: "Ganz anders.")

      get edit_path("Bäume")
      expect(response).to redirect_to(overview_path)
      correct("Bäume", label: "Neu")
      expect(statement("Bäume").edited_at).to be_nil
    end

    it "is closed to a projekt manager of another projekt" do
      login_as(create(:projekt_manager).user)

      get edit_path("Bäume")
      expect(response).to redirect_to(root_path)
      correct("Bäume", label: "Neu")
      move("dismiss", "Bäume")
      expect(statement("Bäume")).to have_attributes(edited_at: nil, dismissed_at: nil)
    end
  end
end
