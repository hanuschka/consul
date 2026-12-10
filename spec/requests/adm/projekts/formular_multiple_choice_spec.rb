require "rails_helper"

describe "Adm formular with a multiple choice", type: :request do
  let(:projekt_phase) { ProjektPhase::FormularPhase.create!(projekt: create(:projekt)) }
  let(:projekt) { projekt_phase.projekt }
  let(:formular) { projekt_phase.formular }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
    login_as(manager.user)
  end

  def page
    Capybara.string(response.body)
  end

  it "offers the multiple choice as field type with the input for its choices" do
    get new_adm_projekts_phase_formular_field_path(projekt_phase)

    expect(page).to have_select("formular_field[kind]",
                                with_options: [I18n.t("adm.projekts.phases.formular.kinds.checkbox")])
    expect(page).to have_field("formular_field[drop_down_options]", visible: :all)
  end

  it "creates a multiple choice with its choices" do
    post adm_projekts_phase_formular_fields_path(projekt_phase),
         params: { formular_field: { name: "Angebot", kind: "checkbox",
                                     drop_down_options: "Obst, Gemüse, Käse" }}

    field = formular.formular_fields.last
    expect(field.kind).to eq "checkbox"
    expect(field.choices).to eq %w[Obst Gemüse Käse]
  end

  it "shows the input for the choices when a multiple choice is edited" do
    field = formular.formular_fields.create!(name: "Angebot", kind: "checkbox",
                                             drop_down_options: "Obst, Käse")

    get edit_adm_projekts_phase_formular_field_path(projekt_phase, field)

    choices = "[data-formular-fields--kind-target='dropdownFields']"
    expect(page).to have_css("#{choices}:not([style*='display: none'])")
    expect(page).to have_field("formular_field[drop_down_options]", with: "Obst, Käse")
  end

  it "lists the ticked choices comma-separated among the submissions" do
    field = formular.formular_fields.create!(name: "Angebot", kind: "checkbox",
                                             drop_down_options: "Obst, Gemüse, Käse")
    formular.formular_answers.create!(answers: { field.key => %w[Obst Käse] })

    get formular_answers_adm_projekts_phase_path(projekt_phase)

    expect(response).to have_http_status(:ok)
    expect(page).to have_css("td.kern-table__cell", exact_text: "Obst, Käse", normalize_ws: true)
  end
end
