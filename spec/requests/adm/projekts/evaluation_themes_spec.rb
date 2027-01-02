require "rails_helper"

describe "Themes of the statements of a phase", type: :request do
  include_context "statements pages"

  let!(:theme) { new_theme("Schatten", summary: "Es ist zu heiß.") }

  def theme_path(record = theme)
    adm_projekts_phase_evaluation_theme_path(phase, record)
  end

  describe "the overview" do
    it "adds up and shows every theme with its statements and people" do
      author = create(:user)
      read_proposal(phase, "Baum", "Verworfen", theme: theme, author: author)
      read_proposal(phase, "Segel", theme: theme, author: author)
      read_proposal(phase, "Ohne")
      statement("Verworfen").update!(dismissed_at: Time.current)
      statement("Ohne").update!(assigned_at: Time.current)

      html = page(overview_path)

      expect(html.find(".adm-statements-bar__figures").text)
        .to eq("3 Beiträge · 4 Aussagen · 1 Thema · 1 nicht zugeordnet · 1 verworfen")
      expect(html.find("article")).to have_link("Schatten", href: theme_path)
        .and have_text("2 Aussagen von 1 Person").and have_text("Es ist zu heiß.").and have_text("Entwurf")
      expect(html.all(".adm-tab[aria-current]").map(&:text).map(&:squish)).to include("Themen (1)")
    end

    it "names what a new evaluation throws away" do
      read_proposal(phase, "Baum", theme: theme)
      statement("Baum").update!(edited_at: Time.current)
      theme.update!(approved_at: Time.current, response: "Wir pflanzen.")

      button = page(overview_path).find("button", text: "Alles neu auswerten")

      expect(button["data-adm--phase-regenerate-confirm-param"])
        .to end_with("Verloren gehen dabei: 1 Korrektur, 1 Freigabe, 1 Antwort.")
    end

    it "lists what has no theme and what was discarded" do
      read_proposal(phase, "Ohne", "Verworfen")
      statement("Verworfen").update!(dismissed_at: Time.current)

      rows = %w[unassigned dismissed].map do |view|
        page("#{overview_path}?view=#{view}").all(".adm-statement-row label").map(&:text)
      end

      expect(rows).to eq([["Ohne"], ["Verworfen"]])
      expect(page(overview_path)).to have_css(".kern-alert--info",
                                              text: "1 Aussage wartet noch auf ein Thema")
    end
  end

  it "shows the statements of a theme with their passage and the way to the contribution" do
    proposal = read_proposal(phase, "Baum <b>", theme: theme, title: "Spielplatz",
                                                description: "Bitte <script>alert(1)</script>mehr Bäume")

    html = page(theme_path)

    expect(html.find(".adm-statement-row mark")).to have_text("Bitte mehr Bäume")
    expect(html).to have_link("Spielplatz", href: adm_projekts_phase_proposal_path(phase, proposal))
    expect(html).to have_field("Baum <b>", type: "checkbox")
    expect(html).to have_link("Aussage „Baum <b>“ bearbeiten")
    expect(response.body).not_to include("alert(1)")
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "creates a theme by hand" do
    post adm_projekts_phase_evaluation_themes_path(phase),
         params: { evaluation_theme: { title: " Neu  hier " }}

    created = phase.evaluation_themes.order(:id).last
    expect(created).to have_attributes(title: "Neu hier", origin: "manual")
    expect(response).to redirect_to(theme_path(created))

    post adm_projekts_phase_evaluation_themes_path(phase), params: { evaluation_theme: { title: " " }}
    expect(flash[:alert]).to be_present
    expect(phase.evaluation_themes.count).to eq(2)
  end

  it "keeps a new title and summary from the next run, and only those" do
    patch theme_path, params: { evaluation_theme: { title: "Schatten", summary: "Es ist zu heiß." }}
    expect(theme.reload.edited_at).to be_nil

    patch theme_path, params: { evaluation_theme: { title: "Mehr Schatten", summary: "Neu" }}
    expect(theme.reload).to have_attributes(title: "Mehr Schatten", summary: "Neu", edited_at: be_present)
    expect(response).to redirect_to(theme_path)
  end

  it "says what is wrong with a title and keeps what was typed" do
    patch theme_path, params: { evaluation_theme: { title: "", summary: "Getippt" }}

    expect(response).to have_http_status(:unprocessable_entity)
    expect(html).to have_css("h1", text: "Schatten")
    expect(html).to have_css("details[open] .kern-error")
    expect(html).to have_field("Zusammenfassung", with: "Getippt")
  end

  it "stores the answer with its author and takes it back" do
    patch theme_path, params: { evaluation_theme: { response: "Wir\r\npflanzen." }}
    expect(theme.reload).to have_attributes(response: "Wir\npflanzen.",
                                            response_author: admin, edited_at: nil,
                                            response_published_at: nil)

    patch theme_path, params: { evaluation_theme: { response: "" }}
    expect(theme.reload).to have_attributes(response: nil, response_author: nil)
  end

  it "approves a theme, names who and what came later, and takes it back" do
    read_proposal(phase, "Baum", theme: theme)

    post approve_adm_projekts_phase_evaluation_theme_path(phase, theme)
    expect(theme.reload).to have_attributes(approved_by: admin, approved_at: be_present)
    expect(page(theme_path)).to have_text("von #{admin.name}.")
      .and have_no_button("Thema „Schatten“ freigeben")

    read_proposal(phase, "Segel", theme: theme)
    EvaluationStatement.where(label: "Segel").update_all(assigned_at: 1.minute.from_now)
    expect(page(theme_path)).to have_text("Seitdem kam 1 Aussage dazu.").and have_text("Erneut freigeben")

    post withdraw_approval_adm_projekts_phase_evaluation_theme_path(phase, theme)
    expect(theme.reload).not_to be_approved
  end

  it "still shows an approval when the account is gone" do
    theme.update!(approved_at: Time.current, approved_by: create(:user))
    theme.approved_by.erase

    expect(page(theme_path)).to have_text("Freigegeben am")
  end

  it "approves all at once, except those without a statement" do
    read_proposal(phase, "Baum", theme: theme)
    empty = new_theme("Leer")

    post approve_all_adm_projekts_phase_evaluation_themes_path(phase)

    expect(theme.reload).to be_approved
    expect(empty.reload).not_to be_approved
    expect(flash[:notice]).to eq("1 Thema ist freigegeben.")
  end

  it "merges two themes and asks for a new approval" do
    other = new_theme("Hitze", approved_at: Time.current, approved_by: admin)
    read_proposal(phase, "Baum", theme: theme)

    post merge_adm_projekts_phase_evaluation_theme_path(phase, theme), params: { other_id: other.id }

    expect(response).to redirect_to(theme_path(other))
    expect(statement("Baum").evaluation_theme).to eq(other)
    expect(other.reload).not_to be_approved
    expect(EvaluationTheme.exists?(theme.id)).to be(false)
  end

  it "does not merge with itself, with nothing or with a theme of another phase" do
    foreign = new_theme("Fremd", projekt_phase: create(:proposal_phase, active: true))

    [theme.id, "", foreign.id].each do |id|
      post merge_adm_projekts_phase_evaluation_theme_path(phase, theme), params: { other_id: id }
      expect(flash[:alert]).to eq("Bitte wählen Sie ein anderes Thema aus.")
    end
    expect(EvaluationTheme.count).to eq(2)
  end

  it "deletes a theme and leaves its statements without one" do
    read_proposal(phase, "Baum", theme: theme)

    delete theme_path

    expect(response).to redirect_to("#{overview_path}?view=themes")
    expect(EvaluationTheme.count).to eq(0)
    expect(statement("Baum")).to have_attributes(evaluation_theme_id: nil, assigned_at: be_present)
  end

  describe "the hint that the key findings still show what was approved before" do
    let(:hint) { "Die „Zentralen Erkenntnisse“ zeigen noch den Stand davor" }
    let(:other) { new_theme("Hitze", approved_at: Time.current) }

    before do
      theme.approve!(admin)
      evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
      evaluation.projekt_phase_evaluations.create!(
        projekt_phase: phase, status: :completed,
        data: { "key_findings" => [{ "title" => "Es ist zu heiß" }],
                "key_findings_themes" => [{ "id" => theme.id, "title" => theme.title }] }
      )
    end

    it "follows a withdrawn approval" do
      post withdraw_approval_adm_projekts_phase_evaluation_theme_path(phase, theme)
      expect(flash[:notice]).to start_with("Die Freigabe für „Schatten“ ist zurückgenommen. #{hint}")
    end

    it "follows a deletion" do
      delete theme_path
      expect(flash[:notice]).to include("„Schatten“ ist gelöscht").and include(hint)
    end

    it "follows a merge, in both directions" do
      post merge_adm_projekts_phase_evaluation_theme_path(phase, other), params: { other_id: theme.id }
      expect(flash[:notice]).to include(hint)

      theme.approve!(admin)
      post merge_adm_projekts_phase_evaluation_theme_path(phase, theme),
           params: { other_id: new_theme("Neu").id }
      expect(flash[:notice]).to include(hint)
    end

    it "does not follow a theme the key findings do not use" do
      theme.withdraw_approval!
      post withdraw_approval_adm_projekts_phase_evaluation_theme_path(phase, other)
      expect(flash[:notice]).to eq("Die Freigabe für „Hitze“ ist zurückgenommen.")
    end
  end

  it "says so when somebody else has deleted the theme, or it belongs to another phase" do
    foreign = new_theme("Fremd", projekt_phase: create(:proposal_phase, active: true))
    theme.destroy!

    [theme, foreign].each do |record|
      patch theme_path(record), params: { evaluation_theme: { title: "Neu" }}
      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to start_with("Das gibt es nicht mehr.")
    end
    expect(foreign.reload.title).to eq("Fremd")
  end

  it "changes nothing while a run is going on" do
    phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: Time.current)

    delete theme_path

    expect(flash[:alert]).to start_with("Die Auswertung läuft gerade.")
    expect(EvaluationTheme.count).to eq(1)
  end

  it "is closed to a projekt manager of another projekt" do
    login_as(create(:projekt_manager).user)

    get theme_path
    expect(response).to redirect_to(root_path)
    delete theme_path
    post approve_adm_projekts_phase_evaluation_theme_path(phase, theme)
    expect(theme.reload).not_to be_approved
  end
end
