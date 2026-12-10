require "rails_helper"

describe Sidebar::ProjektsFilterComponent, type: :component do
  let!(:park) { create(:projekt, name: "Stadtpark") }
  let!(:library) { create(:projekt, name: "Bibliothek") }
  let(:projekts) { Projekt.where(id: [park.id, library.id]).order(:id) }

  def render_filter(params: {}, **attributes)
    allow(vc_test_controller).to receive(:params)
      .and_return(ActionController::Parameters.new(params))

    render_inline(Sidebar::ProjektsFilterComponent.new(
      top_level_active_projekts: projekts,
      top_level_archived_projekts: Projekt.none,
      scoped_projekt_ids: projekts.ids,
      all_resources: Proposal.joins(:projekt_phase),
      **attributes
    ))
  end

  context "inside the filter box" do
    it "renders one focusable checkbox per project that reloads the list on change" do
      render_filter(boxed: true)

      expect(page).to have_css("[data-identifier='filter_projekt_ids'] input[type=checkbox]", count: 2)
      expect(page).to have_css("#projekt_#{park.id}.js-sidebar-checkbox-filter[name='filter_projekt_ids[]']")
      expect(page).not_to have_css("input[type=checkbox][tabindex]")
    end

    it "has no form, no button and no trash icon" do
      render_filter(boxed: true)

      expect(page).not_to have_css("form")
      expect(page).not_to have_css("input[type=submit], button")
      expect(page).not_to have_css(".sidebar-card")
    end

    it "shows the full name and the number of entries of every project" do
      render_filter(boxed: true)

      row = page.find("label[for='projekt_#{park.id}']")

      expect(row).to have_css(".filter-check--text", text: park.page.title)
      expect(row).to have_css(".filter-check--count [aria-hidden=true]", text: "0")
    end

    it "groups the projects in a fieldset described by the reload note of the box" do
      render_filter(boxed: true)

      expect(page).to have_css("fieldset[aria-describedby='filter-box-hint'] legend", visible: :all,
                               text: I18n.t("custom.projekts.sidebar_filter.title"))
    end

    it "checks and highlights the projects given in the params" do
      render_filter(boxed: true, params: { filter_projekt_ids: [library.id.to_s] })

      expect(page).to have_css("#projekt_#{library.id}[checked]")
      expect(page).not_to have_css("#projekt_#{park.id}[checked]")
      expect(page).to have_css("li.selected-option", count: 1)
    end

    it "shows a symbol only when the project has a symbol or a colour of its own" do
      park.update!(color: "#ff0000")
      render_filter(boxed: true)

      expect(page).to have_css("label[for='projekt_#{park.id}'] .filter-check--icon[aria-hidden=true]")
      expect(page).not_to have_css("label[for='projekt_#{library.id}'] .filter-check--icon")
    end
  end

  it "renders nothing with a single project without sub-projects" do
    library.destroy!
    render_filter(boxed: true)

    expect(page).not_to have_css("input")
  end
end
