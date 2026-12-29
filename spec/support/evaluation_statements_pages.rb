# The pages around the statements of a phase, opened by an administrator.
shared_context "statements pages" do
  include EvaluationStatementsHelpers

  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:phase) { create(:proposal_phase, active: true) }
  let(:overview_path) { adm_projekts_phase_evaluation_statements_path(phase) }
  let(:html) { Capybara.string(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    phase.update!(evaluation_statements_status: :completed)
    login_as(admin)
  end

  def new_theme(title, projekt_phase: phase, **attributes)
    projekt_phase.evaluation_themes.create!(title: title, **attributes)
  end

  def page(path)
    get path
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end
end
