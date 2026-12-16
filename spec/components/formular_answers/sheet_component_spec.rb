require "rails_helper"

describe FormularAnswers::SheetComponent, type: :component do
  let(:phase) { create(:formular_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:formular) { phase.formular }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let!(:note_field) do
    formular.formular_fields.create!(name: "Anliegen", kind: "textarea", description: "Worum geht es?")
  end
  let(:answer) { FormularAnswer.new(formular: formular) }

  def fields
    formular.formular_fields.primary.each(&:set_custom_attributes)
  end

  def render_sheet(**options)
    render_inline(described_class.new(formular_answer: answer, formular_fields: fields, **options))
  end

  it "marks a voluntary entry with optional and a required one for a screen reader" do
    render_sheet

    expect(page).to have_css("#formular_field_#{note_field.id} .dt-label .dt-optional",
                             exact_text: I18n.t("custom.user_resources.sheet.optional"))
    expect(page).to have_no_css("#formular_field_#{name_field.id} .dt-optional")
    expect(page).to have_css("input#formular_answer_answers_#{name_field.key}[aria-required='true']")
    expect(page).to have_no_css("textarea[aria-required]")
  end

  it "ties the hint of the backend to its field" do
    render_sheet

    expect(page).to have_css(".dt-help##{note_field.key}_hint", text: "Worum geht es?")
    expect(page).to have_css("textarea[aria-describedby='#{note_field.key}_hint']")
  end

  it "counts the required entries in the card beside the sheet" do
    answer.answers = { name_field.key => "Lena Vogt" }

    render_sheet

    expect(page).to have_css(".formular-sheet-layout.-with-side .formular-sheet--side .dt-checklist")
    expect(page).to have_css(".dt-checklist.dt-complete .dt-checklist-count",
                             exact_text: I18n.t("custom.user_resources.sheet.checklist.count", done: 1, total: 1))
    expect(page).to have_css("li.dt-done[data-formular-item='#{name_field.key}']", text: "Name")
    expect(page).to have_no_css("li[data-formular-item='#{note_field.key}']")
  end

  it "has no card where nothing is required" do
    name_field.update!(required: false)

    render_sheet

    expect(page).to have_css(".js-formular-sheet")
    expect(page).to have_no_css(".formular-sheet-layout.-with-side")
    expect(page).to have_no_css(".dt-checklist, .dt-checklist-short, .formular-sheet--required-note")
  end

  it "names every error at the top with a jump to the field, and at the field" do
    answer.answer_errors = { name_field.key => "Darf nicht leer sein" }

    render_sheet

    expect(page).to have_css(".formular-errors[role='alert'] .formular-errors--title",
                             exact_text: I18n.t("custom.formular_answer.sheet.errors_title", count: 1))
    expect(page).to have_link("Name: Darf nicht leer sein", href: "#formular_field_#{name_field.id}")
    expect(page).to have_css("#formular_field_#{name_field.id}.-invalid .formular-error-text##{name_field.key}_error",
                             text: "Darf nicht leer sein")
    expect(page).to have_css("input[aria-invalid='true'][aria-describedby='#{name_field.key}_error']")
    expect(page).to have_css(".dt-checklist.dt-has-errors li.dt-error[data-formular-item='#{name_field.key}']")
  end

  it "gives a picture and a document the upload field, empty at first" do
    image_field = formular.formular_fields.create!(name: "Foto", kind: "image")
    document_field = formular.formular_fields.create!(name: "Lageplan", kind: "document")

    render_sheet

    expect(page).to have_css("#formular_field_#{image_field.id} .formular-upload.-image[role='group']" \
                             "[aria-labelledby='formular_field_#{image_field.id}_label']")
    expect(page).to have_css("#formular-upload-#{image_field.id}.js-nested-image + a.dt-upload.js-formular-upload-add")
    expect(page).to have_css("#formular_field_#{document_field.id} .formular-upload.-document a.add_fields",
                             text: I18n.t("custom.formular_answer.upload.document_button"))
    expect(page).to have_no_css(".formular-upload-row")
  end

  it "keeps the headings of the backend as sections" do
    formular.formular_fields.create!(name: "Ihre Angaben", kind: "description", description: "Kurz und knapp.")

    render_sheet

    expect(page).to have_css(".formular-section h3", exact_text: "Ihre Angaben")
    expect(page).to have_css(".formular-section--text", text: "Kurz und knapp.")
  end

  describe "a multiple choice" do
    let!(:choice_field) do
      formular.formular_fields.create!(name: "Angebot", kind: "checkbox", required: true,
                                       description: "Mehrere möglich.",
                                       drop_down_options: "Obst, Gemüse, Käse")
    end

    it "groups one labelled box per choice under the title of the field" do
      render_sheet

      group = "#formular_field_#{choice_field.id} fieldset.formular-choices"
      expect(page).to have_css("#{group} > legend.dt-label", text: "Angebot")
      expect(page).to have_css("#{group}[aria-describedby='#{choice_field.key}_hint']")
      expect(page).to have_css("#{group} .dt-help##{choice_field.key}_hint", text: "Mehrere möglich.")
      expect(page).to have_css("#{group} input[type='checkbox']", count: 3)

      %w[Obst Gemüse Käse].each_with_index do |choice, index|
        id = "formular_answer_answers_#{choice_field.key}_#{index}"
        name = "formular_answer[answers][#{choice_field.key}][]"
        expect(page).to have_css("input##{id}[name='#{name}'][value='#{choice}']")
        expect(page).to have_css("label[for='#{id}']", exact_text: choice)
      end
      expect(page).to have_no_css("label[for='formular_answer_answers_#{choice_field.key}']")
      expect(page).to have_no_css("#{group} [aria-required]")
    end

    it "ticks what was ticked before and counts the field as filled in" do
      answer.answers = { name_field.key => "Lena Vogt", choice_field.key => %w[Gemüse] }

      render_sheet

      expect(page).to have_checked_field("Gemüse")
      expect(page).to have_unchecked_field("Obst")
      expect(page).to have_css("li.dt-done[data-formular-item='#{choice_field.key}']")
    end

    it "marks the boxes of a field the server sent back" do
      answer.answer_errors = { choice_field.key => "Darf nicht leer sein" }

      render_sheet

      block = "#formular_field_#{choice_field.id}.-invalid"
      expect(page).to have_css("#{block} input[type='checkbox'][aria-invalid='true']", count: 3)
      described = "#{choice_field.key}_hint #{choice_field.key}_error"
      expect(page).to have_css("#{block} fieldset[aria-describedby='#{described}']")
    end
  end

  it "offers the choices of a dropdown one per option, commas included" do
    dropdown = formular.formular_fields.create!(name: "Ort", kind: "dropdown",
                                                choices_text: "Nord, Mitte\nSüd")

    render_sheet

    select = "#formular_field_#{dropdown.id} select"
    expect(page).to have_css("#{select} option[value='Nord, Mitte']", exact_text: "Nord, Mitte")
    expect(page).to have_css("#{select} option[value='Süd']", exact_text: "Süd")
    expect(page).to have_no_css("#{select} option[value='Nord']")
  end

  it "passes the token of a follow-up letter on" do
    render_sheet(token: "abc123")

    expect(page).to have_css("input[type='hidden'][name='token'][value='abc123']", visible: :hidden)
  end

  it "shows nothing without fields or without an answer" do
    render_inline(described_class.new(formular_answer: answer, formular_fields: []))
    expect(page).to have_no_css(".js-formular-sheet")

    render_inline(described_class.new(formular_answer: nil, formular_fields: fields))
    expect(page).to have_no_css(".js-formular-sheet")
  end
end
