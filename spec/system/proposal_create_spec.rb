require "rails_helper"

describe "Creating a proposal", type: :system do
  let(:user) { create(:user) }
  let(:phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.reload.map_location.update!(latitude: 50.7957, longitude: 7.2045, zoom: 15)
    end
  end

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    page.driver.browser.manage.window.resize_to(1200, 800)
    InvisibleCaptcha.timestamp_enabled = false
    # A saved place looks up its address; no spec goes out to the network.
    allow(Geocoder).to receive(:search).and_return([])
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def fill_in_proposal(title:, description:)
    find("textarea.js-user-resource-form-title").set(title)
    find(".ck-editor__editable").click
    find(".ck-editor__editable").send_keys(description)
  end

  def submit_proposal
    check "proposal_resource_terms", allow_label_click: true
    click_button I18n.t("custom.user_resources.form.submit_button")

    expect(page).to have_content I18n.t("proposals.notice.published")
  end

  it "publishes the proposal with the description from the editor and the point set on the map" do
    visit new_proposal_path(projekt_phase_id: phase.id)

    fill_in_proposal(title: "More trees on the square", description: "Shade for the market days")
    find("[data-map]").click
    expect(find("[data-features-input-for]", visible: false).value).to include("Point")
    submit_proposal

    proposal = Proposal.sole
    expect(page).to have_current_path(proposal_path(proposal))
    expect(proposal).to have_attributes(title: "More trees on the square", author: user, projekt_phase: phase)
    expect(proposal.description).to include "Shade for the market days"
    expect(proposal.map_location.features.to_s).to include("Point")
  end

  it "publishes the proposal with an uploaded image" do
    visit new_proposal_path(projekt_phase_id: phase.id)

    fill_in_proposal(title: "A bench by the fountain", description: "Somewhere to sit in the shade")
    find(".js-direct-image-upload--file-attach-area").click
    find(".js-direct-image-upload--confirm-button").click
    within(".js-direct-image-upload") do
      attach_file Rails.root.join("spec/fixtures/files/clippy.jpg"), make_visible: true
    end
    expect(page).to have_field("proposal[image_attributes][cached_attachment]",
                               type: :hidden, visible: :hidden, with: /\S/)
    submit_proposal

    expect(Proposal.sole.image.attachment).to be_attached
  end
end
