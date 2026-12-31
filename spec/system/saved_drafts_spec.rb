require "rails_helper"

describe "Writing a contribution in two sittings", :saved_drafts, type: :system do
  let(:user) { create(:user) }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    page.driver.browser.manage.window.resize_to(1200, 900)
    InvisibleCaptcha.timestamp_enabled = false
    allow(Geocoder).to receive(:search).and_return([])
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def text(key)
    I18n.t("custom.saved_drafts.#{key}")
  end

  SavedDraftsHelpers::KINDS.each do |name, kind|
    it "saves #{name} with its title only, goes on later and hands it in" do
      phase = draft_phase_for(kind)
      switch_phase_feature(phase, "form.show_map", false)
      visit new_proposal_path(projekt_phase_id: phase.id) if kind == :proposal
      visit new_budget_investment_path(phase.budget) if kind == :budget_investment

      click_button text("save_button")
      expect(page).to have_css("#sheet_error_title")
      expect(page).to have_css(".dt-error-text", count: 1)

      find("textarea.js-user-resource-form-title").set("A bench by the river")
      click_button text("save_button")

      within("#meine-entwuerfe") { click_link text("list.continue"), exact: false }

      expect(find("textarea.js-user-resource-form-title").value).to eq "A bench by the river"
      find(".ck-editor__editable").click
      find(".ck-editor__editable").send_keys("Somewhere to sit")
      check "#{kind}_resource_terms", allow_label_click: true
      click_button I18n.t("custom.user_resources.form.submit_button")

      expect(page).to have_css("h1", text: "A bench by the river")
      expect(page).not_to have_css("main.user-resources-form")
      record_class = kind == :proposal ? Proposal : Budget::Investment
      expect(record_class.sole.description).to include "Somewhere to sit"
      expect(record_class.saved_drafts).to be_empty
    end
  end
end
