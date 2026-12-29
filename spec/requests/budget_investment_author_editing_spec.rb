require "rails_helper"

# A municipality can let authors correct their proposal while the review runs. The end is
# "Valuation finished": from then on the text the reviewers judged stays as it is.
describe "Editing the own budget proposal during the review", type: :request do
  let(:author) { create(:user, :verified) }
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:investment) do
    create(:budget_investment, heading: budget.heading, author: author, title: "A bench by the pond")
  end
  let(:edit_path) { edit_budget_investment_path(budget, investment) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag)
      .and_return("".html_safe)
    InvisibleCaptcha.timestamp_enabled = false
    budget.update_column(:published, true)
    login_as(author)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def switch(value)
    projekt_phase.settings.find_by!(key: "feature.resource.authors_can_edit_during_review")
                 .update!(value: value)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def save_title(title)
    translation = investment.translations.first
    attributes = { "0" => { id: translation.id, locale: translation.locale, title: title }}
    patch budget_investment_path(budget, investment),
          params: { budget_investment: { translations_attributes: attributes }}
  end

  def edit_link?
    get budget_investment_path(budget, investment)
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body).has_css?("a[href='#{edit_path}']")
  end

  def expect_editable
    expect(edit_link?).to be true
    get edit_path
    expect(response).to have_http_status(:ok)
    save_title("Two benches by the pond")
    expect(investment.reload.title).to eq "Two benches by the pond"
  end

  def expect_locked
    expect(edit_link?).to be false
    get edit_path
    expect(response).not_to have_http_status(:ok)
    save_title("Two benches by the pond")
    expect(investment.reload.title).to eq "A bench by the pond"
    expect(investment.edited_by_author_at).to be_nil
  end

  it "is off for a new phase" do
    expect(projekt_phase.feature?("resource.authors_can_edit_during_review")).to be false
  end

  it "is kept by a copied phase" do
    switch("active")
    copy = create(:projekt)
    Projekts::CopyService.call(source: projekt_phase.projekt, copy: copy)
    copied_phase = copy.reload.projekt_phases.find_by(type: "ProjektPhase::BudgetPhase")

    expect(copied_phase.feature?("resource.authors_can_edit_during_review")).to be true
  end

  context "with the switch off" do
    it "allows editing in the submission phase" do
      open_step("accepting")

      expect_editable
    end

    it "ends in the submission phase with the first saved result" do
      open_step("accepting")
      investment.update_columns(feasibility: "feasible")

      expect_locked
    end

    it "ends with the submission phase" do
      open_step("reviewing")

      expect_locked
    end
  end

  context "with the switch on" do
    before { switch("active") }

    %w[accepting reviewing].each do |step|
      it "allows editing in the step #{step} without a result" do
        open_step(step)

        expect_editable
      end

      it "allows editing in the step #{step} with a saved result" do
        open_step(step)
        investment.update_columns(feasibility: "unfeasible", valuator_explanation: "<p>Too close.</p>")

        expect_editable
      end

      it "ends in the step #{step} once the valuation is finished" do
        open_step(step)
        investment.update_columns(feasibility: "feasible", valuation_finished: true)

        expect_locked
      end
    end

    it "ends with the support phase, also without a finished valuation" do
      open_step("selecting")

      expect_locked
    end

    it "never allows it to somebody else" do
      open_step("reviewing")
      login_as(create(:user, :verified))

      expect_locked
    end
  end

  describe "what the reviewers see" do
    let(:admin) { create(:administrator).user }
    let(:valuator) { create(:valuator) }
    let(:review_form_label) { I18n.t("adm.valuation.investments.details.edited_by_author_at") }
    let(:proposal_page_label) { I18n.t("adm.projekts.budget_investments.show.edited_by_author_at") }
    let(:changed_at) { Time.zone.local(2027, 3, 4, 15, 7) }

    before do
      open_step("reviewing")
      investment.valuators << valuator
    end

    def text_of(path)
      get path
      expect(response).to have_http_status(:ok)
      Capybara.string(response.body).text(normalize_ws: true)
    end

    def review_form_text
      login_as(valuator.user)
      text_of(edit_adm_valuation_investment_path(investment))
    end

    def proposal_page_text
      login_as(admin)
      text_of(adm_projekts_phase_budget_investment_path(projekt_phase, investment))
    end

    it "names date and time of the last change by the author in both places" do
      switch("active")
      travel_to(changed_at) do
        open_step("reviewing")
        save_title("Two benches by the pond")

        expect(review_form_text).to include "#{review_form_label}: 04.03.2027 15:07"
        expect(proposal_page_text).to include "#{proposal_page_label} 04.03.2027 15:07"
      end
    end

    it "keeps quiet while the author changed nothing" do
      investment.update!(feasibility: "feasible")

      expect(review_form_text).not_to include review_form_label
      expect(proposal_page_text).not_to include proposal_page_label
    end

    it "says in both forms until when the author can edit" do
      during = I18n.t("adm.projekts.budget_investments.administer.author_editing.during_review")
      first_result = I18n.t("adm.projekts.budget_investments.administer.author_editing.until_first_result")

      expect(review_form_text).to include(first_result)
      expect(proposal_page_text).to include(first_result)

      switch("active")

      expect(review_form_text).to include(during)
      expect(proposal_page_text).to include(during)
      expect(proposal_page_text).not_to include(first_result)
    end
  end
end
