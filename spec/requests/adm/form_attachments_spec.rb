require "rails_helper"

describe "Attachments in /adm forms", type: :request do
  let(:admin) { create(:administrator).user }
  let(:owner) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(admin)
  end

  def attach(attachable, title, filename, content_type)
    attachable.assign_attributes(title: title, user: owner)
    attachable.attachment.attach(
      io: file_fixture(filename).open, filename: filename, content_type: content_type
    )
    attachable.save!
    attachable
  end

  def add_image(record, title)
    attach(Image.new(imageable: record), title, "clippy.jpg", "image/jpeg")
  end

  def add_document(record, title)
    attach(Document.new(documentable: record), title, "empty.pdf", "application/pdf")
  end

  def open_form(path, param, headers: {})
    get path, headers: headers
    expect(response).to have_http_status(:ok)

    Nokogiri::HTML(response.body).css("form").find { |form| form.at_css("[name^='#{param}[']") }
  end

  def template_names(form)
    form.css("template [name]").map { |field| field["name"] }
  end

  def submit(form, changes = {})
    form.css("template").each(&:remove)
    fields = form.css("input, textarea, select").reject do |field|
      field["name"].blank? || field["disabled"] || field["type"].in?(%w[submit file]) ||
        (field["type"].in?(%w[checkbox radio]) && !field["checked"])
    end
    values = fields.to_h { |field| [field["name"], field_value(field)] }

    patch form["action"], params: values.merge(changes)
    expect(response).to have_http_status(:redirect)
  end

  def field_value(field)
    case field.name
    when "textarea" then field.text
    when "select" then field.at_css("option[selected]").to_h["value"].to_s
    else field["value"].to_s
    end
  end

  def field_prefix(form, record)
    form.at_css("input[name$='[id]'][value='#{record.id}']")["name"].delete_suffix("[id]")
  end

  describe "poll answer" do
    let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
    let(:question) { create(:poll_question, poll: create(:poll, projekt_phase: projekt_phase)) }
    let(:answer) { create(:poll_question_answer, question: question) }

    def answer_form
      open_form(
        edit_adm_projekts_phase_poll_question_poll_question_answer_path(projekt_phase, question, answer),
        "poll_question_answer"
      )
    end

    def stored_images
      Image.where(imageable: answer).order(:id)
    end

    it "keeps its images and their owner when it is saved twice without changes" do
      images = [add_image(answer, "First"), add_image(answer, "Second")]
      blob_ids = images.map { |image| image.attachment.blob.id }

      2.times do
        form = answer_form
        images.each { |image| expect(field_prefix(form, image)).to be_present }
        submit(form)
      end

      expect(stored_images).to eq images
      expect(stored_images.map { |image| image.attachment.blob.id }).to eq blob_ids
      expect(stored_images.map(&:title)).to eq %w[First Second]
      expect(stored_images.map(&:user)).to eq [owner, owner]
    end

    it "removes only the image that was removed" do
      first, second, third = %w[First Second Third].map { |title| add_image(answer, title) }

      form = answer_form
      submit(form, "#{field_prefix(form, second)}[_destroy]" => "1")

      expect(stored_images).to eq [first, third]
    end

    it "adds exactly one image" do
      existing = add_image(answer, "First")

      form = answer_form
      template = "poll_question_answer[images_attributes][NEW_RECORD]"
      expect(template_names(form)).to include("#{template}[attachment]", "#{template}[user_id]")
      new_image = template.sub("NEW_RECORD", "1767225600000")
      submit(form, "#{new_image}[attachment]" => fixture_file_upload("clippy.jpg", "image/jpeg"),
                   "#{new_image}[user_id]" => admin.id)

      expect(stored_images.count).to eq 2
      expect(stored_images.first).to eq existing
      expect(stored_images.last.user).to eq admin
    end

    it "takes the new file when a refused image is replaced in the same entry" do
      entry = "poll_question_answer[images_attributes][1767225600000]"
      form = answer_form
      form.css("template").each(&:remove)
      patch form["action"], params: { "#{entry}[attachment]" => fixture_file_upload("1x1.png", "image/png"),
                                      "#{entry}[user_id]" => admin.id }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(stored_images).to be_empty

      refused = Nokogiri::HTML(response.body).css("form")
        .find { |candidate| candidate.at_css("[name^='poll_question_answer[']") }
      expect(refused.css(".kern-error")).to be_present
      cached = refused.at_css("input[name='poll_question_answer[images_attributes][0][cached_attachment]']")
      expect(cached["value"]).to be_present
      submit(refused, "poll_question_answer[images_attributes][0][attachment]" =>
                        fixture_file_upload("clippy.jpg", "image/jpeg"))

      expect(stored_images.map { |image| image.attachment.filename.to_s }).to eq ["clippy.jpg"]
    end

    it "shows its documents, keeps them on save and offers to add one" do
      document = add_document(answer, "Site plan")

      form = answer_form
      expect(form.text).to include("Site plan")
      expect(template_names(form))
        .to include("poll_question_answer[documents_attributes][NEW_RECORD][attachment]")
      submit(form)

      expect(Document.where(documentable: answer)).to eq [document]
    end
  end

  describe "idea" do
    it "shows its documents and removes only the one that was removed" do
      idea = create(:idea)
      kept = add_document(idea, "Site plan")
      removed = add_document(idea, "Old plan")

      form = open_form(edit_adm_ideas_idea_path(idea), "idea", headers: { "Turbo-Frame" => "idea" })
      expect(form.text).to include("Site plan", "Old plan")
      submit(form, "#{field_prefix(form, removed)}[_destroy]" => "1")

      expect(Document.where(documentable: idea)).to eq [kept]
    end
  end
end
