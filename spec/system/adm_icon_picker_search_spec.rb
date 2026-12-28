require "rails_helper"

describe "Searching the icon list in /adm", type: :system do
  let(:admin) { create(:administrator).user }
  let(:phase) { create(:proposal_phase) }

  before { login_as(admin) }

  def visible_icons
    all(".icon-option", visible: true).map { |option| option["data-icon-name"] }
  end

  def search_for(term)
    fill_in I18n.t("components.kern.form.icon_picker_component.search_label"), with: term
  end

  it "narrows the list to matching icons, also for German words, and shows all again when cleared" do
    visit new_adm_projekts_phase_label_path(phase)

    search_for "Fahrrad"

    expect(page).to have_css ".icon-option[data-icon-name='biking']"
    expect(visible_icons).not_to include "tree"
    expect(visible_icons.size).to be < 10

    search_for ""

    expect(page).to have_css ".icon-option", count: Iconable::AVAILABLE_ICONS.size
  end

  it "tells when nothing matches" do
    visit new_adm_projekts_phase_label_path(phase)

    search_for "xyzxyz"

    expect(page).to have_css "[role='status']",
                             text: I18n.t("components.kern.form.icon_picker_component.no_results")
    expect(page).to have_no_css ".icon-option"
  end

  it "keeps the chosen icon while searching for something else and saves it" do
    visit new_adm_projekts_phase_label_path(phase)

    fill_in "projekt_label_name", with: "Parks"
    search_for "Baum"
    find(".icon-option[data-icon-name='tree']").click
    search_for "Fahrrad"
    find("input[type=search]").send_keys(:enter)

    expect(page).to have_current_path(new_adm_projekts_phase_label_path(phase))

    find("button[type=submit]").click

    expect(page).to have_content "Parks"
    expect(phase.projekt_labels.last).to have_attributes(name: "Parks", icon: "tree")
  end
end
