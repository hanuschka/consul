require "rails_helper"

describe FormularAnswers::DoneComponent, type: :component do
  let(:phase) { create(:formular_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:formular) { phase.formular }
  let!(:heading) { formular.formular_fields.create!(name: "Ihre Angaben", kind: "description") }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let!(:note_field) { formular.formular_fields.create!(name: "Anliegen", kind: "textarea") }
  let(:answer) { formular.formular_answers.create!(answers: { name_field.key => "Lena Vogt" }) }

  it "thanks and keeps the answers ready to open" do
    render_inline(described_class.new(formular_answer: answer, formular_fields: formular.formular_fields.primary))

    expect(page).to have_css("h3.formular-done--title[tabindex='-1']",
                             exact_text: I18n.t("custom.formular_answer.notifications.success"))
    expect(page).to have_css("details.formular-done--answers:not([open]) summary",
                             exact_text: I18n.t("custom.formular_answer.done.answers"))
    expect(page).to have_css("dt", exact_text: "Name", visible: :all)
    expect(page).to have_css("dd .formular-done--text", exact_text: "Lena Vogt", visible: :all)
    expect(page).to have_css("dt", exact_text: "Anliegen", visible: :all)
    expect(page).to have_css("dd .formular-done--text", exact_text: "–", visible: :all)
    expect(page).to have_no_css("dt", text: "Ihre Angaben", visible: :all)
  end

  it "says the sentence it is handed" do
    render_inline(described_class.new(formular_answer: answer, formular_fields: [], notification: "Danke schön."))

    expect(page).to have_css(".formular-done--title", exact_text: "Danke schön.")
    expect(page).to have_no_css("details")
  end
end
