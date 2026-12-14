require "rails_helper"

# The formular of the old design shows a multiple choice as a group of labelled boxes as well,
# and its thanks list the ticked choices.
describe "Multiple choice in the formular of the old design", type: :view do
  let(:formular) { create(:formular_phase).formular }
  let!(:choice_field) do
    formular.formular_fields.create!(name: "Angebot", kind: "checkbox", required: true,
                                     description: "Mehrere möglich.", drop_down_options: "Obst, Gemüse, Käse")
  end
  let(:fields) { formular.formular_fields.primary.each(&:set_custom_attributes) }

  def answer_with(*ticked)
    FormularAnswer.new(formular: formular, answers: { choice_field.key => ticked }).tap do |formular_answer|
      formular_answer.answer_errors = {}
    end
  end

  it "groups one labelled box per choice under the title of the field" do
    render partial: "custom/formular_answers/form", locals: { formular_answer: answer_with("Käse"),
                                                              formular_fields: fields }
    page = Capybara.string(rendered)

    group = "fieldset.formular-choices[aria-describedby='#{choice_field.key}_hint']"
    expect(page).to have_css("#{group} > legend", text: "Angebot")
    expect(page).to have_css("fieldset .help-text##{choice_field.key}_hint", text: "Mehrere möglich.")
    name = "formular_answer[answers][#{choice_field.key}][]"
    expect(page).to have_css("fieldset input[type='checkbox'][name='#{name}']", count: 3)
    expect(page).to have_checked_field("Käse")
    expect(page).to have_unchecked_field("Obst")
    expect(page).to have_no_css("label[for='formular_answer[answers][#{choice_field.key}]']")
  end

  it "lists the ticked choices in the thanks" do
    render partial: "custom/formular_answers/success", locals: { formular_answer: answer_with("Obst", "Käse"),
                                                                 formular_fields: fields }

    expect(rendered).to include("Obst, Käse")
  end
end
