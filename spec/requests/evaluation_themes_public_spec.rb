require "rails_helper"

# What becomes of the contributions, on the public page of a phase. Every
# example asks as somebody who is not signed in, unless it says otherwise.
describe "Themes of a phase on its public evaluation", :evaluation_statements, type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let(:theme) do
    phase.evaluation_themes.create!(title: "Kühle Plätze", summary: "Mehr Bäume am Ufer.",
                                    approved_at: 1.minute.from_now)
  end
  let(:visibility) { phase.create_projekt_phase_evaluation_visibility!(show_themes: true) }
  let(:html) { Capybara.string(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: false)
    Setting["ai.evaluation_statements"] = "active"
    visibility
  end

  def load_tab(projekt_phase = phase)
    tab_params = { format: :js, locale: :de, section: "ai_evaluation" }
    get projekt_phase_footer_tab_page_path(projekt_phase.projekt.page, projekt_phase, tab_params), xhr: true
    # The answer is a script that puts the page in place.
    response.body.gsub("\\n", "\n").gsub("\\/", "/").gsub(/\\(["'])/, '\1')
  end

  def shown(projekt_phase = phase)
    Capybara.string(load_tab(projekt_phase))
  end

  def stored_evaluation(status, data)
    phase.create_projekt_phase_evaluation!(projekt_evaluation: ProjektEvaluation.create!(projekt: projekt),
                                           status: status, data: data)
  end

  def project_manager(permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: projekt, projekt_manager: manager, permissions: permissions)
    manager.user
  end

  it "tells what it was about: figures, themes, passages with their link, but no author" do
    proposal = read_proposal(phase, "Bäume pflanzen", theme: theme, title: "Bäume bitte",
                                                      description: "Mehr Schatten am See")
    proposal.author.update!(username: "Unverwechselbar")
    create(:proposal, projekt_phase: phase, admin_accepted: true)

    page = shown

    expect(page).to have_css("h3", text: "Worum ging es?")
    expect(page).to have_css(".evaluation-themes__figures", text: /2\s+Beiträge\s+1\s+Aussage\s+1\s+Thema/)
    expect(page).to have_css("h4", text: "Kühle Plätze")
    expect(page).to have_content("Mehr Bäume am Ufer.")
    expect(page).to have_content("1 Aussage von 1 Person")
    expect(page).to have_css("mark", text: "Mehr Schatten am See")
    expect(page).to have_link("Bäume bitte", href: proposal_path(proposal))
    expect(page).to have_content("KI-gestützt ausgewertet und von der Redaktion freigegeben")
    expect(page).to have_no_content("Unverwechselbar")
    expect(page).to have_no_css(".footer-evaluation-section-toggle")
  end

  it "puts the largest theme first and shows three passages, the others on request" do
    other = phase.evaluation_themes.create!(title: "Radwege", approved_at: 1.minute.from_now)
    read_proposal(phase, "Radweg", theme: other)
    5.times { |number| read_proposal(phase, "Baum #{number}", theme: theme, title: "Baum #{number}") }

    page = shown

    expect(page.all("h4").map(&:text)).to eq ["Kühle Plätze", "Radwege"]
    expect(page).to have_css("details summary", text: "2 weitere Textstellen anzeigen", count: 1)
    expect(page.all("details li", visible: :all).size).to eq 2
    expect(page.all("li.evaluation-theme__passage", visible: :all).size).to eq 6
  end

  it "shows comments, which have no title, and escapes what they contain" do
    comment_phase = create(:comment_phase, projekt: projekt, active: true)
    comment_phase.create_projekt_phase_evaluation_visibility!(show_themes: true)
    comment = create(:comment, commentable: comment_phase, body: "Bänke <script>alert(1)</script> bitte",
                               created_at: Time.zone.local(2026, 5, 3, 12))
    text = EvaluationStatements::ContributionText.new(comment)
    source = comment_phase.evaluation_sources.create!(source: comment, status: :done,
                                                      text_digest: text.digest)
    comment_theme = comment_phase.evaluation_themes.create!(title: "<b>Sitzen</b>",
                                                            approved_at: 1.minute.from_now)
    source.evaluation_statements.create!(start_pos: 0, end_pos: 5, kind: :problem, label: "Bänke",
                                         evaluation_theme: comment_theme, assigned_at: Time.current)

    page = shown(comment_phase)

    expect(page).to have_css("h4", text: "<b>Sitzen</b>")
    expect(page).to have_link("Kommentar vom 03.05.2026", href: comment_path(comment))
    expect(page).to have_css("mark", text: "Bänke")
    expect(response.body).not_to include("<script>alert(1)")
  end

  it "answers only with what was published" do
    read_proposal(phase, "Bäume pflanzen", theme: theme)
    theme.update!(response: "Wir pflanzen zwölf Bäume.")
    expect(load_tab).not_to include("zwölf Bäume")
    expect(response.body).not_to include("Was daraus folgt")

    theme.publish_response!

    expect(shown).to have_css("h5", text: "Was daraus folgt")
    expect(response.body).to include("zwölf Bäume")
  end

  it "keeps drafts and later statements out of the page" do
    draft = phase.evaluation_themes.create!(title: "Nur ein Entwurf")
    read_proposal(phase, "Entwurf", theme: draft)
    read_proposal(phase, "Bäume pflanzen", theme: theme)
    late = read_proposal(phase, "Nachzügler", theme: theme, title: "Kam zu spät")
    statement("Nachzügler").update!(assigned_at: 1.hour.from_now)

    page = shown

    expect(page).to have_content("1 Aussage von 1 Person")
    expect(response.body).not_to include("Nur ein Entwurf")
    expect(response.body).not_to include(late.title)
  end

  it "drops a hidden contribution and a withdrawn approval with the next view" do
    read_proposal(phase, "Bäume pflanzen", theme: theme, title: "Bleibt da")
    hidden = read_proposal(phase, "Bänke", theme: theme, title: "Wird verborgen")
    expect(load_tab).to include("Wird verborgen")

    hidden.hide
    expect(load_tab).to include("Bleibt da")
    expect(response.body).not_to include("Wird verborgen")

    theme.update!(approved_at: nil)
    load_tab
    expect(response.body).not_to include("Kühle Plätze")
  end

  it "gives nothing to visitors while the switch is off, but shows it to who may turn it on" do
    visibility.update!(show_themes: false)
    read_proposal(phase, "Bäume pflanzen", theme: theme)

    load_tab
    expect(response.body).not_to include("Kühle Plätze")

    login_as(project_manager(["manage"]))
    page = shown
    expect(page).to have_css(".evaluation-themes.-hidden-from-public.js-studio-hide-on-preview",
                             text: "Kühle Plätze")
    expect(page).to have_css(".footer-evaluation-section-toggle[data-section-key='themes']")
  end

  it "disappears when the statements are turned off for the instance" do
    read_proposal(phase, "Bäume pflanzen", theme: theme)
    Setting["ai.evaluation_statements"] = nil

    load_tab

    expect(response.body).not_to include("Kühle Plätze")
  end

  it "leaves no trace of an analysis that failed, is running or is hidden" do
    read_proposal(phase, "Bäume pflanzen", theme: theme)
    evaluation = stored_evaluation("failed", {})
    expect(shown).to have_no_css(".adm-empty-state", visible: :all)

    evaluation.update!(status: "completed", data: { "ai_generated_at" => Time.current.iso8601,
                                                    "ai_stats" => { "summary" => "Noch nicht für alle" }})
    expect(load_tab).to include("Kühle Plätze")
    expect(response.body).not_to include("Noch nicht für alle")

    login_as(create(:administrator).user)
    expect(shown).to have_css(".js-footer-evaluation-analysis.js-studio-hide-on-preview",
                              text: "Noch nicht für alle", visible: :all)
  end

  it "stands beside an analysis that is public" do
    read_proposal(phase, "Bäume pflanzen", theme: theme)
    visibility.update!(show_phase_summary: true)
    stored_evaluation("completed", "ai_generated_at" => Time.current.iso8601,
                                    "ai_stats" => { "summary" => "Für alle bestimmt" })

    page = shown

    expect(page).to have_content("Für alle bestimmt")
    expect(page).to have_css("h4", text: "Kühle Plätze")
    expect(page).to have_no_css(".js-footer-evaluation-analysis.js-studio-hide-on-preview")
  end
end
