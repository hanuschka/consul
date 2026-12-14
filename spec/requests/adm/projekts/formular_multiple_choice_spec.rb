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
    expect(page).to have_css("textarea[name='formular_field[choices_text]']", visible: :all)
    expect(page).to have_no_field("formular_field[drop_down_options]", visible: :all)
  end

  it "creates a multiple choice with one choice per line, commas included" do
    post adm_projekts_phase_formular_fields_path(projekt_phase),
         params: { formular_field: { name: "Angebot", kind: "checkbox",
                                     choices_text: "Obst, Gemüse und Salat\r\nKäse\r\n" }}

    field = formular.formular_fields.last
    expect(field.kind).to eq "checkbox"
    expect(field.choices).to eq ["Obst, Gemüse und Salat", "Käse"]
  end

  it "shows the choices one per line when a multiple choice is edited" do
    field = formular.formular_fields.create!(name: "Angebot", kind: "checkbox",
                                             choices_text: "Obst, Gemüse und Salat\nKäse")

    get edit_adm_projekts_phase_formular_field_path(projekt_phase, field)

    choices = "[data-formular-fields--kind-target='dropdownFields']"
    expect(page).to have_css("#{choices}:not([style*='display: none'])")
    expect(page.find("textarea[name='formular_field[choices_text]']").value.strip)
      .to eq "Obst, Gemüse und Salat\nKäse"
  end

  it "shows an older comma-separated list one per line and keeps its choices on saving" do
    field = formular.formular_fields.create!(name: "Angebot", kind: "dropdown",
                                             drop_down_options: "Obst, Käse")

    get edit_adm_projekts_phase_formular_field_path(projekt_phase, field)
    expect(page.find("textarea[name='formular_field[choices_text]']").value.strip).to eq "Obst\nKäse"

    patch adm_projekts_phase_formular_field_path(projekt_phase, field),
          params: { formular_field: { name: "Angebot", choices_text: "Obst\r\nKäse" }}

    expect(field.reload.choices).to eq %w[Obst Käse]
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
