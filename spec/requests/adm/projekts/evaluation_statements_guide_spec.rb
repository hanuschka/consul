require "rails_helper"

describe "The explanation of the themes and statements of a phase", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:phase) { create(:proposal_phase, active: true) }
  let(:path) { adm_projekts_phase_evaluation_statements_path(phase) }
  let(:steps) { ["Aussagen finden", "Themen prüfen", "Freigeben", "Auf der Projektseite zeigen"] }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    login_as(admin)
  end

  def page(url = path)
    get url
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  def theme!(title, **attributes)
    contribution = create(:proposal, projekt_phase: phase, admin_accepted: true, description: "Mehr Schatten")
    source = contribution.evaluation_sources.create!(
      projekt_phase: phase, status: :done,
      text_digest: EvaluationStatements::ContributionText.new(contribution).digest
    )
    phase.evaluation_themes.create!(title: title, **attributes).tap do |theme|
      source.evaluation_statements.create!(kind: :problem, label: "Kurz", start_pos: 0, end_pos: 13,
                                           evaluation_theme: theme, assigned_at: 1.hour.ago)
    end
  end

  def current_step
    current = page.all(".adm-statements-steps [aria-current='step']")
    expect(current.size).to be <= 1
    current.first&.find(".adm-statements-steps__title")&.text
  end

  def hint_open?(html)
    toggle = html.find(".adm-hint__toggle")["aria-expanded"]
    panel = html.find(".adm-hint__panel", visible: :all)
    expect([panel["aria-hidden"], panel[:class].include?("adm-hint__panel--open")])
      .to eq(toggle == "true" ? ["false", true] : ["true", false])

    toggle == "true"
  end

  it "opens the explanation and points to the first step before the first run" do
    create(:proposal, projekt_phase: phase, admin_accepted: true)
    html = page

    expect(html).to have_css("h1", text: "Themen und Aussagen")
    expect(html.all(".adm-statements-steps__title").map(&:text)).to eq steps
    expect(html.all(".adm-hint__steps li strong").map(&:text)).to eq(steps.map { "#{it}:" })
    expect(html.find(".adm-hint__panel")).to have_text("Was ist eine Aussage?")
      .and have_text("Kommen neue Beiträge dazu?")
    expect(hint_open?(html)).to be true
    expect(current_step).to eq "Aussagen finden"
  end

  it "keeps it open while the first run is going on and after it has failed" do
    create(:proposal, projekt_phase: phase, admin_accepted: true)

    phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: Time.current)
    expect(hint_open?(page)).to be true
    expect(current_step).to eq "Aussagen finden"

    phase.update!(evaluation_statements_status: :failed)
    expect(hint_open?(page)).to be true
    expect(current_step).to eq "Aussagen finden"
  end

  it "closes it after the first run and leads on step by step" do
    first = theme!("Schatten")
    second = theme!("Bänke")
    phase.update!(evaluation_statements_status: :completed)
    expect(hint_open?(page)).to be false
    expect(current_step).to eq "Themen prüfen"

    first.approve!(admin)
    expect(current_step).to eq "Freigeben"

    second.approve!(admin)
    expect(current_step).to eq "Auf der Projektseite zeigen"
    expect(page.all(".adm-statements-steps li").map { it.has_text?("erledigt") })
      .to eq [true, true, true, false]

    phase.create_projekt_phase_evaluation_visibility!(themes_choice: "approved")
    expect(current_step).to be_nil
  end

  it "stays closed during a later run" do
    theme!("Schatten")
    phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: Time.current)

    expect(hint_open?(page)).to be false
    expect(current_step).to eq "Aussagen finden"
  end

  it "has no steps without contributions" do
    expect(page).to have_no_css(".adm-statements-steps")
  end

  it "shows an example in the text fields" do
    theme = theme!("Schatten")
    phase.update!(evaluation_statements_status: :completed)

    expect(page.find("[name='evaluation_theme[title]']", visible: :all)[:placeholder])
      .to eq "z. B. Sichere Schulwege"

    html = page(adm_projekts_phase_evaluation_theme_path(phase, theme))
    examples = %w[title summary response].map do |field|
      html.find("[name='evaluation_theme[#{field}]']", visible: :all)[:placeholder]
    end
    expect(examples).to match [/Sichere Schulwege/, /Zebrastreifen und Tempo 30/, /bis zum Sommer/]

    html = page(edit_adm_projekts_phase_statement_path(phase, theme.evaluation_statements.first))
    expect(html.find("[name='statement[label]']")[:placeholder])
      .to eq "z. B. Zebrastreifen vor der Grundschule fehlt"
  end
end
