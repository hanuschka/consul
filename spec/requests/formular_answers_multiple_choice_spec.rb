require "rails_helper"

# A multiple choice (field type checkbox): citizens tick several choices, the answer is the
# list of ticked choices.
describe "Formular answers with a multiple choice" do
  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:formular) { phase.formular }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let!(:choice_field) do
    formular.formular_fields.create!(name: "Angebot", kind: "checkbox", required: true,
                                     drop_down_options: "Obst, Gemüse, Käse")
  end
  let(:submitter) { create(:user) }

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(submitter)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def submit(answers, xhr = false)
    post formular_answers_path, xhr: xhr,
                                params: { formular_answer: { formular_id: formular.id, answers: answers }}
  end

  it "stores the ticked choices as a list in the order of the field" do
    expect { submit(name_field.key => "Lena Vogt", choice_field.key => %w[Käse Obst]) }
      .to change(FormularAnswer, :count).by(1)

    expect(FormularAnswer.last.answers[choice_field.key]).to eq %w[Obst Käse]
  end

  it "keeps only choices the field offers" do
    submit(name_field.key => "Lena Vogt", choice_field.key => ["Gemüse", "Wein", ""])

    expect(FormularAnswer.last.answers[choice_field.key]).to eq %w[Gemüse]
  end

  it "does not save a required multiple choice with nothing ticked" do
    expect { submit(name_field.key => "Lena Vogt") }.not_to change(FormularAnswer, :count)
    expect { submit(name_field.key => "Lena Vogt", choice_field.key => ["Wein"]) }
      .not_to change(FormularAnswer, :count)
  end

  it "saves an optional multiple choice with nothing ticked" do
    choice_field.update!(required: false)

    expect { submit(name_field.key => "Lena Vogt") }.to change(FormularAnswer, :count).by(1)
  end

  it "keeps the ticked choices when the form comes back with an error" do
    submit({ name_field.key => "", choice_field.key => %w[Gemüse] }, true)

    html = response.body[/html\("(.*)"\);/m, 1]
      .gsub('\\"', '"').gsub("\\'", "'").gsub("\\/", "/").gsub("\\n", "\n")
    sheet = Capybara.string(html)
    expect(sheet).to have_checked_field("Gemüse")
    expect(sheet).to have_unchecked_field("Obst")
    expect(sheet).to have_css(".formular-errors", text: "Name")
  end

  it "shows the ticked choices in the thanks" do
    submit({ name_field.key => "Lena Vogt", choice_field.key => %w[Obst Käse] }, true)

    expect(response.body).to include("formular-done")
    expect(response.body).to include("Obst, Käse")
  end
end
