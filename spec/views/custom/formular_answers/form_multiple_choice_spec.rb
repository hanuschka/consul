require "rails_helper"

# The formular of the old design shows a multiple choice as a group of labelled boxes as well.
describe "custom/formular_answers/_form", type: :view do
  let(:formular) { create(:formular_phase).formular }
  let!(:choice_field) do
    formular.formular_fields.create!(name: "Angebot", kind: "checkbox", required: true,
                                     description: "Mehrere möglich.", drop_down_options: "Obst, Gemüse, Käse")
  end
  let(:answer) do
    FormularAnswer.new(formular: formular, answers: { choice_field.key => %w[Käse] }).tap do |formular_answer|
      formular_answer.answer_errors = {}
    end
  end

  before do
    render partial: "custom/formular_answers/form",
           locals: { formular_answer: answer,
                     formular_fields: formular.formular_fields.primary.each(&:set_custom_attributes) }
  end

  it "groups one labelled box per choice under the title of the field" do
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
end
