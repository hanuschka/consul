require "rails_helper"

# The credit belongs to the picture it was typed in for: another picture starts without one.
describe "The image credit while a form of /adm is open", type: :system do
  let(:plan) { create(:municipal_plan) }
  let(:label) { I18n.t("components.kern.form.imageable_image_component.credits_label") }

  before do
    login_as(create(:administrator).user)
  end

  def open_image_block
    visit edit_adm_municipal_plans_municipal_plan_path(plan)
    find("summary", text: "Basic data").click
  end

  def choose_file
    attach_file("municipal_plan[image_attributes][attachment]", file_fixture("clippy.jpg"),
make_visible: true)
  end

  it "keeps a credit typed in before the first picture is chosen" do
    open_image_block
    fill_in label, with: "©Stadt Musterhausen"
    choose_file

    expect(page).to have_css(".kern-form-image__preview img[src^='data:']")
    expect(page).to have_field(label, with: "©Stadt Musterhausen")
  end

  it "empties the credit when the picture is replaced" do
    image = plan.build_image(user: create(:user), credits: "©Altes Archiv")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    open_image_block
    expect(page).to have_field(label, with: "©Altes Archiv")
    choose_file

    expect(page).to have_css(".kern-form-image__preview img[src^='data:']")
    expect(page).to have_field(label, with: "")
  end

  it "empties the credit when the picture is removed" do
    open_image_block
    choose_file
    fill_in label, with: "©Stadt Musterhausen"
    click_button I18n.t("adm.components.attribute_editors.image_component.remove")

    expect(page).to have_css(".kern-form-image__dropzone")
    expect(page).to have_field(label, with: "")
  end

  it "saves the credit with the picture" do
    open_image_block
    choose_file
    fill_in label, with: "©Stadt Musterhausen"
    find("button[type=submit]", text: "Save").click

    expect(page).to have_current_path(adm_municipal_plans_municipal_plan_path(plan))
    expect(plan.reload.image.credits).to eq "©Stadt Musterhausen"
  end
end
