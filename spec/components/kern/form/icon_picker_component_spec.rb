require "rails_helper"

describe Kern::Form::IconPickerComponent, type: :component, controller: ApplicationController do
  let(:label) { ProjektLabel.new(icon: "tree") }
  let(:builder) { KernFormBuilder.new("projekt_label", label, vc_test_controller.view_context, {}) }

  def render_component
    render_inline(Kern::Form::IconPickerComponent.new(form: builder, attribute: :icon, label: "Icon"))
  end

  it "offers a labelled search field above the icons that is not sent with the form" do
    render_component

    search = page.find("input[type=search]")
    expect(search[:name]).to be_nil
    expect(page).to have_css "label[for='#{search[:id]}']",
                             text: I18n.t("components.kern.form.icon_picker_component.search_label")
    expect(page).to have_css "[data-controller='icon-filter'] [data-icon-filter-target='list'] .icon-option"
  end

  it "has an empty status line for the no-results note" do
    render_component

    expect(page).to have_css "[role='status'][data-icon-filter-target='status']", text: "", exact_text: true
    expect(page.find("[data-controller='icon-filter']")["data-icon-filter-no-results-value"])
      .to eq I18n.t("components.kern.form.icon_picker_component.no_results")
  end

  it "gives every icon its name and German and English search terms" do
    render_component

    tree = page.find(".icon-option[data-icon-name='tree']")
    expect(tree["data-icon-terms"]).to include "tree"
    expect(tree["data-icon-terms"]).to include "Baum"
    expect(page).to have_css ".icon-option[data-icon-name]", count: Iconable::AVAILABLE_ICONS.size
  end

  it "keeps the saved icon selected" do
    render_component

    expect(page).to have_css "input[type=radio][value='tree'][checked]"
  end
end
