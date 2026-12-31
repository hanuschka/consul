require "rails_helper"

# What of the themes and answers becomes public, decided in the administration.
describe "Publishing themes and their answers", :evaluation_statements, type: :request do
  include_context "statements pages"

  let(:theme) { new_theme("Schatten", response: "Wir pflanzen.", approved_at: 1.minute.from_now) }
  let(:theme_path) { adm_projekts_phase_evaluation_theme_path(phase, theme) }
  let(:publish_path) { publish_response_adm_projekts_phase_evaluation_theme_path(phase, theme) }
  let(:withdraw_path) { withdraw_response_adm_projekts_phase_evaluation_theme_path(phase, theme) }

  before { read_proposal(phase, "Baum", theme: theme) }

  def show_themes(shown = true)
    phase.create_projekt_phase_evaluation_visibility!(show_themes: shown)
  end

  it "publishes an answer on its own button and takes it back" do
    show_themes
    expect(page(theme_path)).to have_button("Antwort veröffentlichen")
      .and have_text("Speichern veröffentlicht die Antwort nicht.")
      .and have_no_button("Veröffentlichung zurücknehmen")

    post publish_path
    expect(theme.reload).to be_response_published
    expect(page(theme_path)).to have_button("Veröffentlichung zurücknehmen")
      .and have_text("Änderungen sind mit dem Speichern sofort öffentlich.")
      .and have_no_button("Antwort veröffentlichen")

    post withdraw_path
    expect(theme.reload).to have_attributes(response: "Wir pflanzen.", response_published_at: nil)
  end

  it "keeps a published answer public when it is changed, but never publishes by saving" do
    patch theme_path, params: { evaluation_theme: { response: "Neu" }}
    expect(theme.reload).not_to be_response_published

    theme.publish_response!
    patch theme_path, params: { evaluation_theme: { response: "Neuer" }}
    expect(theme.reload).to be_response_published
  end

  it "publishes nothing where there is no answer" do
    theme.update!(response: nil)
    expect(page(theme_path)).to have_no_button("Antwort veröffentlichen")

    post publish_path

    expect(flash[:alert]).to eq("Es gibt noch keine Antwort. Bitte speichern Sie zuerst eine.")
    expect(theme.reload.response_published_at).to be_nil
  end

  it "says why a published answer cannot be seen yet" do
    theme.publish_response!
    expect(page(theme_path)).to have_text("die Themen auf der Projektseite ausgeblendet sind")

    show_themes
    expect(page(theme_path)).to have_text("Auf der Projektseite zu sehen")

    theme.withdraw_approval!
    expect(page(theme_path)).to have_text("das Thema nicht freigegeben ist")
  end

  it "says on both pages whether approved themes are public, with the way to the switch" do
    visibility_path = evaluation_visibility_adm_projekts_projekt_path(phase.projekt, phase_id: phase.id)

    [overview_path, theme_path].each do |path|
      expect(page(path)).to have_text("Die Themen sind auf der Projektseite ausgeblendet.")
        .and have_link("Sichtbarkeit ändern", href: visibility_path)
    end

    show_themes
    [overview_path, theme_path].each do |path|
      expect(page(path)).to have_text("Freigegebene Themen sind sofort auf der Projektseite zu sehen")
    end
  end

  it "warns before a change that visitors see at once" do
    new_theme("Radwege")
    read_proposal(phase, "Weg", theme: EvaluationTheme.find_by(title: "Radwege"))
    expect(page(overview_path)).to have_no_css("form[data-turbo-confirm*='Projektseite']")
    expect(page(theme_path)).to have_no_text("sind mit dem Speichern sofort öffentlich")

    show_themes
    expect(page(overview_path)).to have_css("form[data-turbo-confirm*='sofort auf der Projektseite']")
      .and have_css("[data-adm--phase-regenerate-confirm-param*='verschwinden die bisherigen Themen']")
    expect(page(theme_path)).to have_text("sind mit dem Speichern sofort öffentlich")
      .and have_css("form[data-turbo-confirm*='neu veröffentlichen']", visible: :all)
  end

  describe "the page of all switches" do
    let(:page_path) { evaluation_visibility_adm_projekts_projekt_path(phase.projekt, phase_id: phase.id) }
    let(:own_switch) { "[data-adm--visibility-group-own-switch]" }
    let(:choice) { "[name='projekt_phase_evaluation_visibilities[#{phase.id}][themes_choice]']" }
    let(:automatic_switch) { "input[type=checkbox][name$='[show_topic_clustering]']" }

    def chosen
      page(page_path).find("fieldset #{choice}[checked]", visible: :all).value
    end

    it "offers one choice between the versions of the themes, and no other switch for them" do
      html = page(page_path)
      fieldset = html.find("fieldset", visible: :all)

      expect(fieldset).to have_css("legend", text: "Themen", visible: :all)
      expect(fieldset.all("label", visible: :all).map { it.text.squish })
        .to eq ["Nicht zeigen", "Automatisch gebildete Themen", "Geprüfte Themen"]
      expect(html).to have_no_css(automatic_switch, visible: :all)
      expect(html).to have_no_css(own_switch, visible: :all)
    end

    it "marks what visitors see now" do
      expect(chosen).to eq "none"

      visibility = show_themes
      expect(chosen).to eq "approved"

      visibility.update!(themes_choice: "automatic")
      expect(chosen).to eq "automatic"
    end

    it "keeps the choice without AI, with no button to switch it on together" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      group = page(page_path).find(".evaluation-visibility-subgroup", text: "Themen", visible: :all)

      expect(group).to have_css("input[type=radio]#{choice}", count: 3, visible: :all)
        .and have_no_css("[data-adm--visibility-group-target='groupBulk']", visible: :all)
    end

    it "says when visitors still see the automatic themes although some are approved" do
      visibility = phase.create_projekt_phase_evaluation_visibility!(themes_choice: "automatic")
      evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
      evaluation.projekt_phase_evaluations.create!(
        projekt_phase: phase, status: :completed,
        data: { "phase_id" => phase.id, "phase_type" => phase.type,
                "ai_stats" => { "topic_clustering" => [{ "name" => "Verkehr" }] }}
      )
      text = "Besucher sehen weiter die automatisch gebildeten Themen"
      expect(page(page_path)).to have_text(text)
      expect(page(overview_path)).to have_text(text)

      theme.withdraw_approval!
      expect(page(page_path)).to have_no_text(text)
      expect(page(overview_path)).to have_text(text)

      visibility.update!(themes_choice: "approved")
      expect(page(overview_path)).to have_no_text(text)
    end

    it "says when the checked themes are chosen before one is approved" do
      text = "Noch ist kein Thema freigegeben"
      show_themes
      expect(page(page_path)).to have_no_text(text)

      theme.withdraw_approval!
      expect(page(page_path)).to have_text(text)
        .and have_css("a[href='#{overview_path}']", text: "Themen prüfen und freigeben")
    end

    it "has a plain switch for the automatic themes while the function is off" do
      Setting["ai.evaluation_statements"] = ""
      html = page(page_path)

      expect(html).to have_css("label:has(#{automatic_switch})", text: /\A\s*Themen\s/, visible: :all)
      expect(html).to have_no_css(choice, visible: :all)
    end

    it "has a switch of its own for the approved themes of a comment phase" do
      comment_phase = create(:comment_phase, projekt: phase.projekt, active: true)
      path = evaluation_visibility_adm_projekts_projekt_path(phase.projekt, phase_id: comment_phase.id)
      switch = "[name='projekt_phase_evaluation_visibilities[#{comment_phase.id}][show_themes]']"

      expect(page(path)).to have_css("input[type=checkbox]#{switch}#{own_switch}", count: 1, visible: :all)
    end

    it "saves the choice" do
      patch update_evaluation_visibility_adm_projekts_projekt_path(phase.projekt), params: {
        projekt_phase_evaluation_visibilities: { phase.id => { show_kpis: "1", themes_choice: "automatic" }}
      }

      visibility = phase.reload.projekt_phase_evaluation_visibility
      expect(visibility.themes_choice).to eq "automatic"
      expect(visibility.visible_sections).to contain_exactly("kpis", "topic_clustering")
    end
  end

  it "answers what the tab shows apart from where the switch of the analysis stands" do
    patch toggle_evaluation_section_visibility_adm_projekts_projekt_path(phase.projekt, format: :json),
          params: { phase_id: phase.id, section_key: "themes", visible: true }

    expect(response.parsed_body).to include("tabs" => include("ai" => true),
                                            "switches" => include("ai" => false))
  end

  it "promises no tab to visitors for an analysis that is not there yet" do
    phase.settings.find_or_create_by!(key: "feature.general.public_ai_stats").update!(value: "active")

    patch toggle_evaluation_section_visibility_adm_projekts_projekt_path(phase.projekt, format: :json),
          params: { phase_id: phase.id, section_key: "themes", visible: false }

    expect(response.parsed_body["tabs"]).to include("ai" => false)
  end

  it "refuses a project manager without rights for the projekt" do
    login_as(create(:projekt_manager).user)
    post publish_path
    expect(theme.reload).not_to be_response_published

    patch toggle_evaluation_section_visibility_adm_projekts_projekt_path(phase.projekt, format: :json),
          params: { phase_id: phase.id, section_key: "themes", visible: true }
    expect(phase.reload.projekt_phase_evaluation_visibility&.show_themes).to be_falsey
  end

  it "lets the project's manager publish and turn the switch on" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    login_as(manager.user)

    post publish_path
    expect(theme.reload).to be_response_published

    patch toggle_evaluation_section_visibility_adm_projekts_projekt_path(phase.projekt, format: :json),
          params: { phase_id: phase.id, section_key: "themes", visible: true }
    expect(phase.reload.projekt_phase_evaluation_visibility.show_themes).to be true
    expect(response.parsed_body["tabs"]).to include("ai" => true)
  end
end
